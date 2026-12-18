<?php
// Build the platform icons and a compact in-app emblem from the supplied artwork.
chdir(dirname(__DIR__));
$source = imagecreatefrompng('assets/nojoom-rent-car-logo.png');
$paths = array_merge(
    glob('ios/Runner/Assets.xcassets/AppIcon.appiconset/*.png'),
    glob('android/app/src/main/res/mipmap-*/ic_launcher.png'),
    glob('web/icons/*.png')
);
$sizes = ['assets/nojoom-emblem.png' => 256, 'web/favicon.png' => 64];
foreach ($paths as $path) {
    $sizes[$path] = getimagesize($path)[0];
}
foreach ([1 => '', 2 => '@2x', 3 => '@3x'] as $scale => $suffix) {
    $sizes["ios/Runner/Assets.xcassets/LaunchImage.imageset/LaunchImage$suffix.png"] = 144 * $scale;
}
foreach ($sizes as $path => $size) {
    $output = imagecreatetruecolor($size, $size);
    imagefill($output, 0, 0, imagecolorallocate($output, 255, 255, 255));
    // Keep the complete emblem inside the circular safe area of maskable icons.
    $padding = str_contains($path, 'maskable') ? (int) ceil($size * 0.1) : 0;
    $width = $size - 2 * $padding;
    imagecopyresampled($output, $source, $padding, $padding, 0, 0, $width, $width, imagesx($source), imagesy($source));
    if (!imagepng($output, $path)) {
        throw new RuntimeException("Failed to write $path");
    }
}
