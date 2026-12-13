# Export the approved artwork at Android resource densities. Windows PowerShell.
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName PresentationCore, WindowsBase
$root = (Resolve-Path "$PSScriptRoot/..").Path
$res = "$root/app/android/app/src/main/res"
$art = [Windows.Media.Imaging.BitmapImage]::new([Uri]"$root/docs/icon-concepts/1-v2.png")

function Export-IconPng([string]$Path, [int]$Size, [int]$Width, [double]$Radius = 0) {
    $visual = [Windows.Media.DrawingVisual]::new()
    [Windows.Media.RenderOptions]::SetBitmapScalingMode($visual, 'HighQuality')
    $dc = $visual.RenderOpen()
    $canvas = [Windows.Rect]::new(0, 0, $Size, $Size)
    if ($Width -eq 0) {
        $dc.DrawRectangle([Windows.Media.Brushes]::SteelBlue, $null, $canvas)
    } else {
        $offset = ($Size - $Width) / 2
        $scale = $Width / $art.PixelWidth
        $scaled = [Windows.Media.Imaging.TransformedBitmap]::new($art, [Windows.Media.ScaleTransform]::new($scale, $scale))
        $brush = [Windows.Media.ImageBrush]::new($scaled)
        $brush.ViewportUnits = 'Absolute'
        # Continue the image beyond the visible adaptive mask for launcher motion.
        $brush.TileMode = 'FlipXY'
        $brush.Viewport = [Windows.Rect]::new($offset, $offset, $Width, $Width)
        if ($Radius -gt 0) {
            $dc.PushClip([Windows.Media.RectangleGeometry]::new($brush.Viewport, $Radius, $Radius))
        }
        $dc.DrawRectangle($brush, $null, $canvas)
        if ($Radius -gt 0) { $dc.Pop() }
    }
    $dc.Close()
    $bitmap = [Windows.Media.Imaging.RenderTargetBitmap]::new($Size, $Size, 96, 96, [Windows.Media.PixelFormats]::Pbgra32)
    $bitmap.Render($visual)
    $encoder = [Windows.Media.Imaging.PngBitmapEncoder]::new()
    $encoder.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($bitmap))
    $stream = [IO.File]::Create($Path)
    try { $encoder.Save($stream) } finally { $stream.Dispose() }
}

foreach ($entry in @{m=1; h=1.5; xh=2; xxh=3; xxxh=4}.GetEnumerator()) {
    $d = $entry.Value
    $density = $entry.Key + 'dpi'
    $folder = "$res/mipmap-$density"
    Export-IconPng "$folder/ic_launcher.png" (48*$d) (48*$d) (48*$d*0.22)
    Export-IconPng "$folder/ic_launcher_foreground.png" (108*$d) (72*$d)
    Export-IconPng "$folder/ic_launcher_background.png" (108*$d) 0
    Export-IconPng "$res/drawable-$density/splash_icon.png" (288*$d) (188*$d) (94*$d)
}
Export-IconPng "$root/docs/store/icon-512.png" 512 512
