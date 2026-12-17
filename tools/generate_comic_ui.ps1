# Generates transparent comic/webtoon-style UI PNG assets into assets/ui/comic/
# Usage: powershell -ExecutionPolicy Bypass -File tools/generate_comic_ui.ps1

Add-Type -AssemblyName System.Drawing

$outDir = Join-Path $PSScriptRoot "..\assets\ui\comic"
New-Item -ItemType Directory -Force -Path $outDir | Out-Null

function New-Canvas([int]$w, [int]$h) {
    $bmp = New-Object System.Drawing.Bitmap($w, $h, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
    $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
    $g.Clear([System.Drawing.Color]::Transparent)
    return @{ bmp = $bmp; g = $g }
}

function Save-Canvas($c, [string]$name) {
    $path = Join-Path $outDir $name
    $c.bmp.Save($path, [System.Drawing.Imaging.ImageFormat]::Png)
    $c.g.Dispose()
    $c.bmp.Dispose()
    Write-Output "Generated $name"
}

function Col([int]$a, [int]$r, [int]$g, [int]$b) {
    return [System.Drawing.Color]::FromArgb($a, $r, $g, $b)
}

function Add-RoundedRect([System.Drawing.Drawing2D.GraphicsPath]$path, [float]$x, [float]$y, [float]$w, [float]$h, [float]$r) {
    if ($r -le 0.5) {
        $path.AddRectangle([System.Drawing.RectangleF]::new($x, $y, $w, $h))
        return
    }
    $d = $r * 2.0
    $path.AddArc($x, $y, $d, $d, 180, 90)
    $path.AddArc($x + $w - $d, $y, $d, $d, 270, 90)
    $path.AddArc($x + $w - $d, $y + $h - $d, $d, $d, 0, 90)
    $path.AddArc($x, $y + $h - $d, $d, $d, 90, 90)
    $path.CloseFigure()
}

function Draw-HalftoneCorners($g, [float]$x, [float]$y, [float]$w, [float]$h, [System.Drawing.Color]$dotColor, [float]$step = 14.0) {
    $brush = New-Object System.Drawing.SolidBrush($dotColor)
    $maxDist = [math]::Min($w, $h) * 0.42
    for ($py = $y + 8; $py -lt ($y + $h - 8); $py += $step) {
        $row = [int](($py - $y) / $step)
        $xOff = if ($row % 2 -eq 0) { 0.0 } else { $step * 0.5 }
        for ($px = $x + 8 + $xOff; $px -lt ($x + $w - 8); $px += $step) {
            # Distance from top-right and bottom-left corners
            $d1 = [math]::Sqrt([math]::Pow($px - ($x + $w), 2) + [math]::Pow($py - $y, 2))
            $d2 = [math]::Sqrt([math]::Pow($px - $x, 2) + [math]::Pow($py - ($y + $h), 2))
            $d = [math]::Min($d1, $d2)
            if ($d -lt $maxDist) {
                $t = 1.0 - ($d / $maxDist)
                $r = 1.2 + $t * 3.2
                $g.FillEllipse($brush, [float]($px - $r), [float]($py - $r), [float]($r * 2), [float]($r * 2))
            }
        }
    }
    $brush.Dispose()
}

$inkColor = Col 255 20 22 28
$shadowColor = Col 235 16 18 24
$creamTop = Col 255 253 249 238
$creamBot = Col 255 244 234 210
$halftoneWarm = Col 45 212 178 120

# =====================================================================
# 1. Main Comic Window Panel (9-slice friendly: 512x320)
# =====================================================================
$c = New-Canvas 512 320
$g = $c.g
# Hard comic drop shadow
$shBrush = New-Object System.Drawing.SolidBrush($shadowColor)
$g.FillRectangle($shBrush, 16, 16, 488, 296)
# Cream paper fill
$rect = New-Object System.Drawing.RectangleF(8, 8, 488, 296)
$grad = New-Object System.Drawing.Drawing2D.LinearGradientBrush($rect, $creamTop, $creamBot, 90.0)
$g.FillRectangle($grad, $rect)
# Subtle halftone dots in corners
$g.SetClip($rect)
Draw-HalftoneCorners $g 8 8 488 296 $halftoneWarm 14.0
$g.ResetClip()
# Inner crisp highlight line
$hiPen = New-Object System.Drawing.Pen((Col 180 255 255 255), 3.0)
$g.DrawRectangle($hiPen, 14, 14, 476, 284)
# Thick black ink border
$inkPen = New-Object System.Drawing.Pen($inkColor, 7.0)
$inkPen.LineJoin = [System.Drawing.Drawing2D.LineJoin]::Miter
$g.DrawRectangle($inkPen, 8, 8, 488, 296)
$shBrush.Dispose(); $grad.Dispose(); $hiPen.Dispose(); $inkPen.Dispose()
Save-Canvas $c "panel_main_frame.png"

# =====================================================================
# 2. Cream Comic Sub-Card (detail card / portrait card: 320x320)
# =====================================================================
$c = New-Canvas 320 320
$g = $c.g
$shBrush = New-Object System.Drawing.SolidBrush($shadowColor)
$g.FillRectangle($shBrush, 13, 13, 298, 298)
$rect = New-Object System.Drawing.RectangleF(6, 6, 298, 298)
$grad = New-Object System.Drawing.Drawing2D.LinearGradientBrush($rect, (Col 255 255 252 244), (Col 255 245 236 214), 90.0)
$g.FillRectangle($grad, $rect)
$g.SetClip($rect)
Draw-HalftoneCorners $g 6 6 298 298 (Col 42 204 170 112) 12.0
$g.ResetClip()
$inkPen = New-Object System.Drawing.Pen($inkColor, 6.0)
$g.DrawRectangle($inkPen, 6, 6, 298, 298)
$shBrush.Dispose(); $grad.Dispose(); $inkPen.Dispose()
Save-Canvas $c "panel_card_cream.png"

# =====================================================================
# 3. Dark Navy Top Header Bar (512x76)
# =====================================================================
$c = New-Canvas 512 76
$g = $c.g
$rect = New-Object System.Drawing.RectangleF(4, 4, 504, 68)
$grad = New-Object System.Drawing.Drawing2D.LinearGradientBrush($rect, (Col 255 42 60 88), (Col 255 24 36 56), 90.0)
$g.FillRectangle($grad, $rect)
$hiPen = New-Object System.Drawing.Pen((Col 75 140 185 235), 3.0)
$g.DrawLine($hiPen, 8, 9, 504, 9)
$inkPen = New-Object System.Drawing.Pen($inkColor, 6.0)
$g.DrawRectangle($inkPen, 4, 4, 504, 68)
$grad.Dispose(); $hiPen.Dispose(); $inkPen.Dispose()
Save-Canvas $c "panel_header_bar.png"

# =====================================================================
# 4. Comic Starburst Title Badge (420x210)
# =====================================================================
$c = New-Canvas 420 210
$g = $c.g
$cx = 205.0; $cy = 108.0

function Make-Starburst([float]$cx, [float]$cy, [float]$rxOuter, [float]$ryOuter, [float]$rxInner, [float]$ryInner, [int]$spikes, [float]$phase) {
    $pts = New-Object 'System.Drawing.PointF[]' ($spikes * 2)
    for ($i = 0; $i -lt $spikes * 2; $i++) {
        $ang = $phase + ($i * [math]::PI / $spikes)
        $isOut = ($i % 2 -eq 0)
        $jitter = if ($isOut) { 0.88 + 0.24 * [math]::Sin($i * 2.7 + 0.5) } else { 0.92 + 0.16 * [math]::Cos($i * 1.9) }
        $rx = $(if ($isOut) { $rxOuter } else { $rxInner }) * $jitter
        $ry = $(if ($isOut) { $ryOuter } else { $ryInner }) * $jitter
        $pts[$i] = [System.Drawing.PointF]::new([float]($cx + [math]::Cos($ang) * $rx), [float]($cy + [math]::Sin($ang) * $ry))
    }
    return $pts
}

# Outer red/crimson burst shadow + fill
$outerPtsSh = Make-Starburst ($cx + 6) ($cy + 7) 182 88 124 58 14 0.12
$shBrush = New-Object System.Drawing.SolidBrush($shadowColor)
$g.FillPolygon($shBrush, $outerPtsSh)

$outerPts = Make-Starburst $cx $cy 182 88 124 58 14 0.12
$redGrad = New-Object System.Drawing.Drawing2D.LinearGradientBrush([System.Drawing.RectangleF]::new(20, 15, 370, 180), (Col 255 242 74 52), (Col 255 196 34 28), 90.0)
$g.FillPolygon($redGrad, $outerPts)
$inkPen = New-Object System.Drawing.Pen($inkColor, 6.0)
$inkPen.LineJoin = [System.Drawing.Drawing2D.LineJoin]::Miter
$g.DrawPolygon($inkPen, $outerPts)

# Inner golden-yellow burst
$innerPts = Make-Starburst $cx $cy 156 72 104 46 14 0.12
$yelGrad = New-Object System.Drawing.Drawing2D.LinearGradientBrush([System.Drawing.RectangleF]::new(45, 30, 320, 150), (Col 255 255 232 74), (Col 255 246 164 26), 90.0)
$g.FillPolygon($yelGrad, $innerPts)
$thinInk = New-Object System.Drawing.Pen($inkColor, 3.5)
$g.DrawPolygon($thinInk, $innerPts)

# Subtle halftone inside yellow burst
$clipPath = New-Object System.Drawing.Drawing2D.GraphicsPath
$clipPath.AddPolygon($innerPts)
$g.SetClip($clipPath)
$htBrush = New-Object System.Drawing.SolidBrush((Col 55 225 110 20))
for ($py = 40; $py -lt 180; $py += 11) {
    for ($px = 60; $px -lt 350; $px += 11) {
        if ($py -gt 115) {
            $r = 1.2 + (($py - 115) / 65.0) * 2.4
            $g.FillEllipse($htBrush, [float]($px - $r), [float]($py - $r), [float]($r * 2), [float]($r * 2))
        }
    }
}
$g.ResetClip()

# Little comic 4-point sparkle stars around badge
function Draw-Sparkle($g, [float]$sx, [float]$sy, [float]$rad, [System.Drawing.Color]$fill) {
    $pts = New-Object 'System.Drawing.PointF[]' 10
    for ($i = 0; $i -lt 10; $i++) {
        $a = -([math]::PI / 2) + ($i * [math]::PI / 5)
        $r = if ($i % 2 -eq 0) { $rad } else { $rad * 0.42 }
        $pts[$i] = [System.Drawing.PointF]::new([float]($sx + [math]::Cos($a) * $r), [float]($sy + [math]::Sin($a) * $r))
    }
    $b = New-Object System.Drawing.SolidBrush($fill)
    $p = New-Object System.Drawing.Pen($inkColor, 2.8)
    $g.FillPolygon($b, $pts)
    $g.DrawPolygon($p, $pts)
    $b.Dispose(); $p.Dispose()
}
Draw-Sparkle $g 365 38 15 (Col 255 255 224 72)
Draw-Sparkle $g 42 158 12 (Col 255 255 224 72)

$shBrush.Dispose(); $redGrad.Dispose(); $yelGrad.Dispose(); $inkPen.Dispose(); $thinInk.Dispose(); $clipPath.Dispose(); $htBrush.Dispose()
Save-Canvas $c "badge_starburst.png"

# =====================================================================
# 5. Slanted Stat Pill (280x56)
# =====================================================================
$c = New-Canvas 280 56
$g = $c.g
$ptsSh = @(
    [System.Drawing.PointF]::new(22, 11),
    [System.Drawing.PointF]::new(274, 11),
    [System.Drawing.PointF]::new(262, 51),
    [System.Drawing.PointF]::new(10, 51)
)
$pts = @(
    [System.Drawing.PointF]::new(18, 6),
    [System.Drawing.PointF]::new(270, 6),
    [System.Drawing.PointF]::new(258, 46),
    [System.Drawing.PointF]::new(6, 46)
)
$shBrush = New-Object System.Drawing.SolidBrush($shadowColor)
$g.FillPolygon($shBrush, $ptsSh)
$grad = New-Object System.Drawing.Drawing2D.LinearGradientBrush([System.Drawing.RectangleF]::new(6, 6, 264, 40), (Col 255 56 122 168), (Col 255 28 62 96), 90.0)
$g.FillPolygon($grad, $pts)
$inkPen = New-Object System.Drawing.Pen($inkColor, 4.5)
$g.DrawPolygon($inkPen, $pts)
$shBrush.Dispose(); $grad.Dispose(); $inkPen.Dispose()
Save-Canvas $c "pill_stat_bar.png"

# =====================================================================
# 6. Slanted Comic Tabs (220x68)
# =====================================================================
$tabDefs = @{
    "tab_red.png"      = @((Col 255 235 82 62), (Col 255 190 42 32))
    "tab_blue.png"     = @((Col 255 82 162 224), (Col 255 44 112 176))
    "tab_yellow.png"   = @((Col 255 245 192 56), (Col 255 212 142 26))
    "tab_green.png"    = @((Col 255 96 184 114), (Col 255 58 138 78))
    "tab_purple.png"   = @((Col 255 152 104 206), (Col 255 106 62 158))
    "tab_inactive.png" = @((Col 255 68 84 108), (Col 255 42 54 74))
}
foreach ($kv in $tabDefs.GetEnumerator()) {
    $c = New-Canvas 220 68
    $g = $c.g
    $pts = @(
        [System.Drawing.PointF]::new(22, 6),
        [System.Drawing.PointF]::new(212, 6),
        [System.Drawing.PointF]::new(198, 64),
        [System.Drawing.PointF]::new(8, 64)
    )
    $grad = New-Object System.Drawing.Drawing2D.LinearGradientBrush([System.Drawing.RectangleF]::new(8, 6, 204, 58), $kv.Value[0], $kv.Value[1], 90.0)
    $g.FillPolygon($grad, $pts)
    # Top comic glossy stripe
    $hiPts = @(
        [System.Drawing.PointF]::new(25, 11),
        [System.Drawing.PointF]::new(207, 11),
        [System.Drawing.PointF]::new(204, 21),
        [System.Drawing.PointF]::new(22, 21)
    )
    $hiBrush = New-Object System.Drawing.SolidBrush((Col 70 255 255 255))
    $g.FillPolygon($hiBrush, $hiPts)
    $inkPen = New-Object System.Drawing.Pen($inkColor, 5.0)
    $inkPen.LineJoin = [System.Drawing.Drawing2D.LineJoin]::Miter
    $g.DrawPolygon($inkPen, $pts)
    $grad.Dispose(); $hiBrush.Dispose(); $inkPen.Dispose()
    Save-Canvas $c $kv.Key
}

# =====================================================================
# 7. Close (X) & Help (?) Comic Buttons (88x88)
# =====================================================================
# Close X
$c = New-Canvas 88 88
$g = $c.g
$ptsSh = @(
    [System.Drawing.PointF]::new(14, 14),
    [System.Drawing.PointF]::new(82, 12),
    [System.Drawing.PointF]::new(76, 82),
    [System.Drawing.PointF]::new(10, 80)
)
$pts = @(
    [System.Drawing.PointF]::new(10, 10),
    [System.Drawing.PointF]::new(78, 8),
    [System.Drawing.PointF]::new(72, 78),
    [System.Drawing.PointF]::new(6, 76)
)
$shBrush = New-Object System.Drawing.SolidBrush($shadowColor)
$g.FillPolygon($shBrush, $ptsSh)
$grad = New-Object System.Drawing.Drawing2D.LinearGradientBrush([System.Drawing.RectangleF]::new(6, 8, 72, 70), (Col 255 236 74 58), (Col 255 186 38 28), 90.0)
$g.FillPolygon($grad, $pts)
$inkPen = New-Object System.Drawing.Pen($inkColor, 5.0)
$g.DrawPolygon($inkPen, $pts)
# Bold X with black outline
$xOutline = New-Object System.Drawing.Pen($inkColor, 15.0)
$xOutline.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
$xOutline.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
$xWhite = New-Object System.Drawing.Pen((Col 255 255 255 255), 8.5)
$xWhite.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
$xWhite.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
$g.DrawLine($xOutline, 26, 26, 58, 58)
$g.DrawLine($xOutline, 58, 26, 26, 58)
$g.DrawLine($xWhite, 26, 26, 58, 58)
$g.DrawLine($xWhite, 58, 26, 26, 58)
$shBrush.Dispose(); $grad.Dispose(); $inkPen.Dispose(); $xOutline.Dispose(); $xWhite.Dispose()
Save-Canvas $c "btn_close_comic.png"

# Help ?
$c = New-Canvas 88 88
$g = $c.g
$shBrush = New-Object System.Drawing.SolidBrush($shadowColor)
$g.FillPolygon($shBrush, $ptsSh)
$grad = New-Object System.Drawing.Drawing2D.LinearGradientBrush([System.Drawing.RectangleF]::new(6, 8, 72, 70), (Col 255 252 212 72), (Col 255 224 156 32), 90.0)
$g.FillPolygon($grad, $pts)
$inkPen = New-Object System.Drawing.Pen($inkColor, 5.0)
$g.DrawPolygon($inkPen, $pts)
# Bold "?" glyph
$font = New-Object System.Drawing.Font("Arial", 40, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
$sf = New-Object System.Drawing.StringFormat
$sf.Alignment = [System.Drawing.StringAlignment]::Center
$sf.LineAlignment = [System.Drawing.StringAlignment]::Center
$inkBrush = New-Object System.Drawing.SolidBrush($inkColor)
$g.DrawString("?", $font, $inkBrush, [System.Drawing.RectangleF]::new(6, 10, 72, 68), $sf)
$shBrush.Dispose(); $grad.Dispose(); $inkPen.Dispose(); $font.Dispose(); $sf.Dispose(); $inkBrush.Dispose()
Save-Canvas $c "btn_help_comic.png"

# =====================================================================
# 8. Comic Action Buttons (260x76)
# =====================================================================
$btnDefs = @{
    "btn_comic_yellow.png" = @((Col 255 252 206 64), (Col 255 228 152 24))
    "btn_comic_blue.png"   = @((Col 255 76 168 232), (Col 255 38 114 178))
    "btn_comic_red.png"    = @((Col 255 234 86 72), (Col 255 186 44 36))
    "btn_comic_cream.png"  = @((Col 255 254 250 240), (Col 255 232 222 198))
}
foreach ($kv in $btnDefs.GetEnumerator()) {
    $c = New-Canvas 260 76
    $g = $c.g
    $shPts = @(
        [System.Drawing.PointF]::new(22, 12),
        [System.Drawing.PointF]::new(254, 12),
        [System.Drawing.PointF]::new(242, 70),
        [System.Drawing.PointF]::new(10, 70)
    )
    $pts = @(
        [System.Drawing.PointF]::new(16, 6),
        [System.Drawing.PointF]::new(248, 6),
        [System.Drawing.PointF]::new(236, 64),
        [System.Drawing.PointF]::new(4, 64)
    )
    $shBrush = New-Object System.Drawing.SolidBrush($shadowColor)
    $g.FillPolygon($shBrush, $shPts)
    $grad = New-Object System.Drawing.Drawing2D.LinearGradientBrush([System.Drawing.RectangleF]::new(4, 6, 244, 58), $kv.Value[0], $kv.Value[1], 90.0)
    $g.FillPolygon($grad, $pts)
    $hiPts = @(
        [System.Drawing.PointF]::new(20, 11),
        [System.Drawing.PointF]::new(242, 11),
        [System.Drawing.PointF]::new(239, 22),
        [System.Drawing.PointF]::new(17, 22)
    )
    $hiBrush = New-Object System.Drawing.SolidBrush((Col 85 255 255 255))
    $g.FillPolygon($hiBrush, $hiPts)
    $inkPen = New-Object System.Drawing.Pen($inkColor, 5.0)
    $inkPen.LineJoin = [System.Drawing.Drawing2D.LineJoin]::Miter
    $g.DrawPolygon($inkPen, $pts)
    $shBrush.Dispose(); $grad.Dispose(); $hiBrush.Dispose(); $inkPen.Dispose()
    Save-Canvas $c $kv.Key
}

# =====================================================================
# 9. Skill Tree Nodes (Circle & Hex: 128x128)
# =====================================================================
function Make-CircleNode([string]$file, [System.Drawing.Color]$ringA, [System.Drawing.Color]$ringB, [System.Drawing.Color]$innerBg, [bool]$glow, [bool]$locked) {
    $c = New-Canvas 128 128
    $g = $c.g
    if ($glow) {
        $gp = New-Object System.Drawing.Drawing2D.GraphicsPath
        $gp.AddEllipse(4, 4, 120, 120)
        $pgb = New-Object System.Drawing.Drawing2D.PathGradientBrush($gp)
        $pgb.CenterColor = Col 200 $ringA.R $ringA.G $ringA.B
        $pgb.SurroundColors = @((Col 0 $ringA.R $ringA.G $ringA.B))
        $g.FillEllipse($pgb, 4, 4, 120, 120)
        $pgb.Dispose(); $gp.Dispose()
    }
    # Shadow
    $shBrush = New-Object System.Drawing.SolidBrush((Col 170 16 18 24))
    $g.FillEllipse($shBrush, 18, 20, 96, 96)
    # Outer metallic/comic ring
    $grad = New-Object System.Drawing.Drawing2D.LinearGradientBrush([System.Drawing.RectangleF]::new(14, 14, 96, 96), $ringA, $ringB, 90.0)
    $g.FillEllipse($grad, 14, 14, 96, 96)
    # Inner fill
    $inBrush = New-Object System.Drawing.SolidBrush($innerBg)
    $g.FillEllipse($inBrush, 24, 24, 76, 76)
    # Ink borders
    $inkOuter = New-Object System.Drawing.Pen($inkColor, 5.0)
    $inkInner = New-Object System.Drawing.Pen($inkColor, 3.0)
    $g.DrawEllipse($inkOuter, 14, 14, 96, 96)
    $g.DrawEllipse($inkInner, 24, 24, 76, 76)
    if ($locked) {
        # Padlock badge top-right
        $lb = New-Object System.Drawing.SolidBrush((Col 255 210 215 224))
        $lp = New-Object System.Drawing.Pen($inkColor, 3.0)
        $g.DrawArc($lp, 84, 12, 18, 18, 180, 180)
        $g.FillRectangle($lb, 80, 22, 26, 22)
        $g.DrawRectangle($lp, 80, 22, 26, 22)
        $kb = New-Object System.Drawing.SolidBrush($inkColor)
        $g.FillEllipse($kb, 90, 29, 6, 6)
        $lb.Dispose(); $lp.Dispose(); $kb.Dispose()
    }
    $shBrush.Dispose(); $grad.Dispose(); $inBrush.Dispose(); $inkOuter.Dispose(); $inkInner.Dispose()
    Save-Canvas $c $file
}

Make-CircleNode "node_skill_circle_unlocked.png" (Col 255 252 214 84) (Col 255 206 132 28) (Col 255 72 44 36) $false $false
Make-CircleNode "node_skill_circle_selected.png" (Col 255 255 112 72) (Col 255 212 42 32) (Col 255 96 28 24) $true $false
Make-CircleNode "node_skill_circle_locked.png"   (Col 255 148 156 168) (Col 255 92 98 110) (Col 255 58 62 72) $false $true

function Make-HexNode([string]$file, [System.Drawing.Color]$ringA, [System.Drawing.Color]$ringB, [System.Drawing.Color]$innerBg, [bool]$locked) {
    $c = New-Canvas 128 128
    $g = $c.g
    $outer = New-Object 'System.Drawing.PointF[]' 6
    $inner = New-Object 'System.Drawing.PointF[]' 6
    $sh    = New-Object 'System.Drawing.PointF[]' 6
    for ($i = 0; $i -lt 6; $i++) {
        $a = ($i * [math]::PI / 3.0)
        $outer[$i] = [System.Drawing.PointF]::new([float](62 + [math]::Cos($a) * 50), [float](62 + [math]::Sin($a) * 50))
        $inner[$i] = [System.Drawing.PointF]::new([float](62 + [math]::Cos($a) * 39), [float](62 + [math]::Sin($a) * 39))
        $sh[$i]    = [System.Drawing.PointF]::new([float](66 + [math]::Cos($a) * 50), [float](67 + [math]::Sin($a) * 50))
    }
    $shBrush = New-Object System.Drawing.SolidBrush((Col 175 16 18 24))
    $g.FillPolygon($shBrush, $sh)
    $grad = New-Object System.Drawing.Drawing2D.LinearGradientBrush([System.Drawing.RectangleF]::new(10, 10, 104, 104), $ringA, $ringB, 90.0)
    $g.FillPolygon($grad, $outer)
    $inBrush = New-Object System.Drawing.SolidBrush($innerBg)
    $g.FillPolygon($inBrush, $inner)
    $inkOuter = New-Object System.Drawing.Pen($inkColor, 5.0)
    $inkInner = New-Object System.Drawing.Pen($inkColor, 3.0)
    $g.DrawPolygon($inkOuter, $outer)
    $g.DrawPolygon($inkInner, $inner)
    if ($locked) {
        $lb = New-Object System.Drawing.SolidBrush((Col 255 210 215 224))
        $lp = New-Object System.Drawing.Pen($inkColor, 3.0)
        $g.DrawArc($lp, 84, 12, 18, 18, 180, 180)
        $g.FillRectangle($lb, 80, 22, 26, 22)
        $g.DrawRectangle($lp, 80, 22, 26, 22)
        $lb.Dispose(); $lp.Dispose()
    }
    $shBrush.Dispose(); $grad.Dispose(); $inBrush.Dispose(); $inkOuter.Dispose(); $inkInner.Dispose()
    Save-Canvas $c $file
}

Make-HexNode "node_skill_hex_unlocked.png" (Col 255 245 104 68) (Col 255 184 42 28) (Col 255 68 32 28) $false
Make-HexNode "node_skill_hex_locked.png"   (Col 255 148 156 168) (Col 255 92 98 110) (Col 255 58 62 72) $true

# =====================================================================
# 10. Quickslot Skill Card Frame (116x138)
# =====================================================================
$c = New-Canvas 116 138
$g = $c.g
$shPts = @(
    [System.Drawing.PointF]::new(18, 12),
    [System.Drawing.PointF]::new(112, 12),
    [System.Drawing.PointF]::new(102, 134),
    [System.Drawing.PointF]::new(8, 134)
)
$pts = @(
    [System.Drawing.PointF]::new(14, 8),
    [System.Drawing.PointF]::new(108, 8),
    [System.Drawing.PointF]::new(98, 130),
    [System.Drawing.PointF]::new(4, 130)
)
$shBrush = New-Object System.Drawing.SolidBrush($shadowColor)
$g.FillPolygon($shBrush, $shPts)
$bgBrush = New-Object System.Drawing.SolidBrush((Col 255 250 244 228))
$g.FillPolygon($bgBrush, $pts)
# Dark inner icon box
$inPts = @(
    [System.Drawing.PointF]::new(20, 24),
    [System.Drawing.PointF]::new(100, 24),
    [System.Drawing.PointF]::new(92, 102),
    [System.Drawing.PointF]::new(12, 102)
)
$inBrush = New-Object System.Drawing.SolidBrush((Col 255 44 48 62))
$g.FillPolygon($inBrush, $inPts)
# Bottom red strip
$botPts = @(
    [System.Drawing.PointF]::new(11, 105),
    [System.Drawing.PointF]::new(93, 105),
    [System.Drawing.PointF]::new(91, 126),
    [System.Drawing.PointF]::new(9, 126)
)
$botBrush = New-Object System.Drawing.SolidBrush((Col 255 212 56 44))
$g.FillPolygon($botBrush, $botPts)
$inkPen = New-Object System.Drawing.Pen($inkColor, 4.5)
$g.DrawPolygon($inkPen, $pts)
$thinPen = New-Object System.Drawing.Pen($inkColor, 3.0)
$g.DrawPolygon($thinPen, $inPts)
$shBrush.Dispose(); $bgBrush.Dispose(); $inBrush.Dispose(); $botBrush.Dispose(); $inkPen.Dispose(); $thinPen.Dispose()
Save-Canvas $c "slot_quickskill_frame.png"

# =====================================================================
# 11. Inventory & Equipment Slots (128x128)
# =====================================================================
# Equipment slot
$c = New-Canvas 128 128
$g = $c.g
$shBrush = New-Object System.Drawing.SolidBrush($shadowColor)
$g.FillRectangle($shBrush, 12, 12, 108, 108)
$grad = New-Object System.Drawing.Drawing2D.LinearGradientBrush([System.Drawing.RectangleF]::new(6, 6, 108, 108), (Col 255 252 246 226), (Col 255 234 214 176), 90.0)
$g.FillRectangle($grad, 6, 6, 108, 108)
$goldPen = New-Object System.Drawing.Pen((Col 255 224 166 56), 5.0)
$g.DrawRectangle($goldPen, 12, 12, 96, 96)
$inkPen = New-Object System.Drawing.Pen($inkColor, 5.0)
$g.DrawRectangle($inkPen, 6, 6, 108, 108)
$shBrush.Dispose(); $grad.Dispose(); $goldPen.Dispose(); $inkPen.Dispose()
Save-Canvas $c "slot_equip_frame.png"

# Filled inventory item slot
$c = New-Canvas 128 128
$g = $c.g
$shBrush = New-Object System.Drawing.SolidBrush((Col 180 16 18 24))
$g.FillRectangle($shBrush, 11, 11, 110, 110)
$grad = New-Object System.Drawing.Drawing2D.LinearGradientBrush([System.Drawing.RectangleF]::new(6, 6, 110, 110), (Col 255 246 242 232), (Col 255 226 218 202), 90.0)
$g.FillRectangle($grad, 6, 6, 110, 110)
$inkPen = New-Object System.Drawing.Pen($inkColor, 4.5)
$g.DrawRectangle($inkPen, 6, 6, 110, 110)
$shBrush.Dispose(); $grad.Dispose(); $inkPen.Dispose()
Save-Canvas $c "slot_item_grid.png"

# Selected inventory item slot
$c = New-Canvas 128 128
$g = $c.g
$shBrush = New-Object System.Drawing.SolidBrush($shadowColor)
$g.FillRectangle($shBrush, 11, 11, 110, 110)
$grad = New-Object System.Drawing.Drawing2D.LinearGradientBrush([System.Drawing.RectangleF]::new(6, 6, 110, 110), (Col 255 255 232 132), (Col 255 242 178 46), 90.0)
$g.FillRectangle($grad, 6, 6, 110, 110)
$inBrush = New-Object System.Drawing.SolidBrush((Col 255 255 248 230))
$g.FillRectangle($inBrush, 14, 14, 94, 94)
$inkPen = New-Object System.Drawing.Pen($inkColor, 5.5)
$g.DrawRectangle($inkPen, 6, 6, 110, 110)
$shBrush.Dispose(); $grad.Dispose(); $inBrush.Dispose(); $inkPen.Dispose()
Save-Canvas $c "slot_item_selected.png"

# Empty dashed inventory slot
$c = New-Canvas 128 128
$g = $c.g
$fillBrush = New-Object System.Drawing.SolidBrush((Col 120 232 222 200))
$g.FillRectangle($fillBrush, 8, 8, 112, 112)
$dashPen = New-Object System.Drawing.Pen((Col 170 120 112 98), 3.5)
$dashPen.DashPattern = @([float]4.0, [float]2.5)
$g.DrawRectangle($dashPen, 8, 8, 112, 112)
$fillBrush.Dispose(); $dashPen.Dispose()
Save-Canvas $c "slot_item_empty.png"

# =====================================================================
# 12. Banner for Quickslot Title (420x58)
# =====================================================================
$c = New-Canvas 420 58
$g = $c.g
$shPts = @(
    [System.Drawing.PointF]::new(18, 10),
    [System.Drawing.PointF]::new(414, 10),
    [System.Drawing.PointF]::new(404, 52),
    [System.Drawing.PointF]::new(8, 52)
)
$pts = @(
    [System.Drawing.PointF]::new(14, 6),
    [System.Drawing.PointF]::new(410, 6),
    [System.Drawing.PointF]::new(400, 48),
    [System.Drawing.PointF]::new(4, 48)
)
$shBrush = New-Object System.Drawing.SolidBrush($shadowColor)
$g.FillPolygon($shBrush, $shPts)
$grad = New-Object System.Drawing.Drawing2D.LinearGradientBrush([System.Drawing.RectangleF]::new(4, 6, 406, 42), (Col 255 255 218 76), (Col 255 238 168 32), 90.0)
$g.FillPolygon($grad, $pts)
$inkPen = New-Object System.Drawing.Pen($inkColor, 4.5)
$g.DrawPolygon($inkPen, $pts)
$shBrush.Dispose(); $grad.Dispose(); $inkPen.Dispose()
Save-Canvas $c "banner_quickslot_title.png"

# =====================================================================
# 13. Nameplate & Character Panel Comic Speed-Line Background
# =====================================================================
$c = New-Canvas 320 96
$g = $c.g
# White slanted name box
$topPts = @(
    [System.Drawing.PointF]::new(14, 6),
    [System.Drawing.PointF]::new(308, 6),
    [System.Drawing.PointF]::new(298, 54),
    [System.Drawing.PointF]::new(6, 54)
)
$botPts = @(
    [System.Drawing.PointF]::new(22, 54),
    [System.Drawing.PointF]::new(260, 54),
    [System.Drawing.PointF]::new(252, 88),
    [System.Drawing.PointF]::new(14, 88)
)
$whiteB = New-Object System.Drawing.SolidBrush((Col 255 254 252 246))
$darkB = New-Object System.Drawing.SolidBrush($inkColor)
$inkPen = New-Object System.Drawing.Pen($inkColor, 4.5)
$g.FillPolygon($darkB, $botPts)
$g.FillPolygon($whiteB, $topPts)
$g.DrawPolygon($inkPen, $topPts)
$whiteB.Dispose(); $darkB.Dispose(); $inkPen.Dispose()
Save-Canvas $c "badge_name_plate.png"

# Character panel speed-line / radial halftone bg (360x520)
$c = New-Canvas 360 520
$g = $c.g
$rect = New-Object System.Drawing.RectangleF(0, 0, 360, 520)
$bgGrad = New-Object System.Drawing.Drawing2D.LinearGradientBrush($rect, (Col 255 254 250 242), (Col 255 244 234 214), 90.0)
$g.FillRectangle($bgGrad, $rect)
# Subtle comic speed lines radiating from center
$linePen = New-Object System.Drawing.Pen((Col 36 184 160 124), 2.0)
$cx = 180.0; $cy = 230.0
for ($i = 0; $i -lt 36; $i++) {
    $a = $i * (2.0 * [math]::PI / 36.0)
    $r1 = 105.0 + ($i % 3) * 18.0
    $r2 = 340.0
    $g.DrawLine($linePen, [float]($cx + [math]::Cos($a) * $r1), [float]($cy + [math]::Sin($a) * $r1), [float]($cx + [math]::Cos($a) * $r2), [float]($cy + [math]::Sin($a) * $r2))
}
Draw-HalftoneCorners $g 0 0 360 520 (Col 36 205 175 125) 14.0
$bgGrad.Dispose(); $linePen.Dispose()
Save-Canvas $c "char_panel_bg.png"

# =====================================================================
# 14. Comic Currency Icons: Gold Coin & Ruby Gem (64x64)
# =====================================================================
# Gold coin
$c = New-Canvas 64 64
$g = $c.g
$grad = New-Object System.Drawing.Drawing2D.LinearGradientBrush([System.Drawing.RectangleF]::new(8, 8, 48, 48), (Col 255 255 224 88), (Col 255 218 142 22), 90.0)
$g.FillEllipse($grad, 8, 8, 48, 48)
$inPen = New-Object System.Drawing.Pen((Col 255 186 114 18), 3.0)
$g.DrawEllipse($inPen, 15, 15, 34, 34)
$inkPen = New-Object System.Drawing.Pen($inkColor, 4.0)
$g.DrawEllipse($inkPen, 8, 8, 48, 48)
$font = New-Object System.Drawing.Font("Arial", 22, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
$sf = New-Object System.Drawing.StringFormat; $sf.Alignment = "Center"; $sf.LineAlignment = "Center"
$b = New-Object System.Drawing.SolidBrush((Col 255 148 82 12))
$g.DrawString("G", $font, $b, [System.Drawing.RectangleF]::new(8, 9, 48, 48), $sf)
$grad.Dispose(); $inPen.Dispose(); $inkPen.Dispose(); $font.Dispose(); $sf.Dispose(); $b.Dispose()
Save-Canvas $c "icon_coin_gold.png"

# Ruby gem
$c = New-Canvas 64 64
$g = $c.g
$pts = @(
    [System.Drawing.PointF]::new(18, 12),
    [System.Drawing.PointF]::new(46, 12),
    [System.Drawing.PointF]::new(56, 26),
    [System.Drawing.PointF]::new(32, 56),
    [System.Drawing.PointF]::new(8, 26)
)
$grad = New-Object System.Drawing.Drawing2D.LinearGradientBrush([System.Drawing.RectangleF]::new(8, 12, 48, 44), (Col 255 255 96 124), (Col 255 184 22 54), 90.0)
$g.FillPolygon($grad, $pts)
$hi = @(
    [System.Drawing.PointF]::new(22, 16),
    [System.Drawing.PointF]::new(42, 16),
    [System.Drawing.PointF]::new(46, 25),
    [System.Drawing.PointF]::new(18, 25)
)
$hb = New-Object System.Drawing.SolidBrush((Col 110 255 220 230))
$g.FillPolygon($hb, $hi)
$inkPen = New-Object System.Drawing.Pen($inkColor, 4.0)
$g.DrawPolygon($inkPen, $pts)
$grad.Dispose(); $hb.Dispose(); $inkPen.Dispose()
Save-Canvas $c "icon_gem_ruby.png"

Write-Output "All comic UI PNG assets generated in $outDir"
