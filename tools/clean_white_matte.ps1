# Removes residual white background pixels & white anti-alias fringes from transparent PNGs
# Usage: powershell -ExecutionPolicy Bypass -File tools/clean_white_matte.ps1

Add-Type -AssemblyName System.Drawing

$csharp = @"
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Imaging;
using System.Runtime.InteropServices;

public static class MatteCleaner {
    public static int CleanFile(string path, int edgePasses) {
        Bitmap src = new Bitmap(path);
        int w = src.Width, h = src.Height;
        Bitmap dst = new Bitmap(w, h, PixelFormat.Format32bppArgb);
        using (Graphics g = Graphics.FromImage(dst)) {
            g.DrawImage(src, 0, 0, w, h);
        }
        src.Dispose();

        Rectangle rect = new Rectangle(0, 0, w, h);
        BitmapData data = dst.LockBits(rect, ImageLockMode.ReadWrite, PixelFormat.Format32bppArgb);
        int bytes = Math.Abs(data.Stride) * h;
        byte[] buf = new byte[bytes];
        Marshal.Copy(data.Scan0, buf, 0, bytes);
        int stride = data.Stride;
        int fixedCount = 0;

        // Pass 1: Border flood-fill to clear any remaining near-white opaque/semi-opaque background islands touching edges
        bool[] visited = new bool[w * h];
        Queue<int> q = new Queue<int>();
        Action<int, int> tryEnqueue = (x, y) => {
            if (x < 0 || x >= w || y < 0 || y >= h) return;
            int idx = y * w + x;
            if (visited[idx]) return;
            int off = y * stride + x * 4;
            byte b = buf[off], g = buf[off + 1], r = buf[off + 2], a = buf[off + 3];
            int maxC = Math.Max(r, Math.Max(g, b));
            int minC = Math.Min(r, Math.Min(g, b));
            bool isWhiteBg = (a < 25) || (minC >= 230 && (maxC - minC) <= 22);
            if (isWhiteBg) {
                visited[idx] = true;
                q.Enqueue(idx);
            }
        };
        for (int x = 0; x < w; x++) { tryEnqueue(x, 0); tryEnqueue(x, h - 1); }
        for (int y = 0; y < h; y++) { tryEnqueue(0, y); tryEnqueue(w - 1, y); }

        while (q.Count > 0) {
            int idx = q.Dequeue();
            int x = idx % w, y = idx / w;
            int off = y * stride + x * 4;
            if (buf[off + 3] != 0) {
                buf[off] = 0; buf[off + 1] = 0; buf[off + 2] = 0; buf[off + 3] = 0;
                fixedCount++;
            }
            tryEnqueue(x + 1, y); tryEnqueue(x - 1, y);
            tryEnqueue(x, y + 1); tryEnqueue(x, y - 1);
        }

        // Pass 2: Iterative white-fringe erosion & color decontamination on pixels adjacent to transparency
        for (int pass = 0; pass < edgePasses; pass++) {
            byte[] next = (byte[])buf.Clone();
            for (int y = 0; y < h; y++) {
                for (int x = 0; x < w; x++) {
                    int off = y * stride + x * 4;
                    byte a = buf[off + 3];
                    if (a == 0) continue;

                    // Check if adjacent to a transparent or very-low-alpha pixel
                    bool touchesTrans = false;
                    int nr = 0, ng = 0, nb = 0, nc = 0;
                    for (int dy = -1; dy <= 1; dy++) {
                        int ny = y + dy;
                        if (ny < 0 || ny >= h) { touchesTrans = true; continue; }
                        for (int dx = -1; dx <= 1; dx++) {
                            if (dx == 0 && dy == 0) continue;
                            int nx = x + dx;
                            if (nx < 0 || nx >= w) { touchesTrans = true; continue; }
                            int noff = ny * stride + nx * 4;
                            byte na = buf[noff + 3];
                            if (na < 30) {
                                touchesTrans = true;
                            } else if (na > 235) {
                                int nmax = Math.Max(buf[noff + 2], Math.Max(buf[noff + 1], buf[noff]));
                                int nmin = Math.Min(buf[noff + 2], Math.Min(buf[noff + 1], buf[noff]));
                                // Collect non-white solid neighbor colors for clean decontamination
                                if (!(nmin > 215 && (nmax - nmin) < 25)) {
                                    nb += buf[noff]; ng += buf[noff + 1]; nr += buf[noff + 2]; nc++;
                                }
                            }
                        }
                    }

                    byte b = buf[off], g = buf[off + 1], r = buf[off + 2];
                    int maxC = Math.Max(r, Math.Max(g, b));
                    int minC = Math.Min(r, Math.Min(g, b));
                    int sat = maxC - minC;

                    if (touchesTrans) {
                        // Desaturated bright white fringe pixel touching transparency -> remove
                        if ((minC >= 200 && sat <= 32) || (a < 180 && minC >= 180 && sat <= 40)) {
                            next[off] = 0; next[off + 1] = 0; next[off + 2] = 0; next[off + 3] = 0;
                            fixedCount++;
                            continue;
                        }
                    }

                    // Semi-transparent edge pixel: unblend white matte
                    if (a < 245 && minC > 165) {
                        double alpha = a / 255.0;
                        if (nc > 0 && sat < 45) {
                            // Replace washed-out white-matted RGB with clean solid neighbor color
                            next[off]     = (byte)(nb / nc);
                            next[off + 1] = (byte)(ng / nc);
                            next[off + 2] = (byte)(nr / nc);
                            next[off + 3] = (byte)Math.Max(0, (int)(a * 0.85));
                            fixedCount++;
                        } else if (alpha > 0.12) {
                            int ur = Math.Max(0, Math.Min(255, (int)Math.Round((r - (1.0 - alpha) * 255.0) / alpha)));
                            int ug = Math.Max(0, Math.Min(255, (int)Math.Round((g - (1.0 - alpha) * 255.0) / alpha)));
                            int ub = Math.Max(0, Math.Min(255, (int)Math.Round((b - (1.0 - alpha) * 255.0) / alpha)));
                            next[off] = (byte)ub; next[off + 1] = (byte)ug; next[off + 2] = (byte)ur;
                            fixedCount++;
                        } else {
                            next[off] = 0; next[off + 1] = 0; next[off + 2] = 0; next[off + 3] = 0;
                            fixedCount++;
                        }
                    }
                }
            }
            buf = next;
        }

        // Zero RGB on all fully transparent pixels (prevents bilinear white halo in GPU sampling)
        for (int i = 0; i < bytes; i += 4) {
            if (buf[i + 3] == 0) {
                buf[i] = 0; buf[i + 1] = 0; buf[i + 2] = 0;
            }
        }

        Marshal.Copy(buf, 0, data.Scan0, bytes);
        dst.UnlockBits(data);
        dst.Save(path, ImageFormat.Png);
        dst.Dispose();
        return fixedCount;
    }
}
"@

Add-Type -TypeDefinition $csharp -ReferencedAssemblies System.Drawing

$targets = @(
    "assets\ui\hud\icon_skill_dash.png",
    "assets\ui\hud\icon_skill_kick.png",
    "assets\ui\hud\icon_skill_slash.png",
    "assets\ui\hud\icon_skill_stomp.png",
    "assets\ui\hud\icon_skill_tornado.png",
    "assets\ui\hud\icon_item_hp_potion.png",
    "assets\ui\hud\icon_item_sp_potion.png",
    "assets\ui\hud\icon_item_scroll.png",
    "assets\ui\hud\char_kimjinah_portrait.png",
    "assets\ui\hud\char_kimjinah_fullbody.png"
)

$root = Join-Path $PSScriptRoot ".."
foreach ($rel in $targets) {
    $full = Join-Path $root $rel
    if (Test-Path $full) {
        $passes = if ($rel -like "*char_*") { 2 } else { 3 }
        $n = [MatteCleaner]::CleanFile($full, $passes)
        Write-Output "Cleaned $rel ($n pixels decontaminated)"
    }
}
