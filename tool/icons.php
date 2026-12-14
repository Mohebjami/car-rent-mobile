<?php
// Rasterize Roadora's road monogram at each launcher size.
$art = imagecreatetruecolor(1200,1200);
imagefill($art,0,0,0x2456f5);
imagefilledpolygon($art,[190,910,478,275,608,275,423,910],0xffffff);
imagefilledpolygon($art,[610,275,729,275,1030,910,793,910],0xffffff);
imagefilledpolygon($art,[525,910,563,715,639,715,675,910],0xa6c3ff);
imagefilledpolygon($art,[570,625,591,485,611,485,630,625],0xa6c3ff);
imagefilledpolygon($art,[579,275,661,275,627,435,584,435],0x2456f5);
$paths=array_merge(glob('ios/Runner/Assets.xcassets/AppIcon.appiconset/*.png'),glob('android/app/src/main/res/mipmap-*/ic_launcher.png'),glob('web/icons/*.png'),['web/favicon.png']);
foreach($paths as $path){
 [$size]=getimagesize($path);
 $out=imagecreatetruecolor($size,$size);
 imagecopyresampled($out,$art,0,0,0,0,$size,$size,1200,1200);
 imagepng($out,$path);
}
