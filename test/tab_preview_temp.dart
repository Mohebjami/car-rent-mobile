import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:roadora/core/ui.dart';
import 'navigation_test.dart' show showTabs;
void main(){
 setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    for(final family in ['Manrope','Vazirmatn','packages/cupertino_icons/CupertinoIcons','MaterialIcons']) {
      final path = switch(family){
        'MaterialIcons'=>'fonts/MaterialIcons-Regular.otf',
        'packages/cupertino_icons/CupertinoIcons'=>'packages/cupertino_icons/assets/CupertinoIcons.ttf',
        _=>'assets/fonts/$family.ttf',
      };
      await (FontLoader(family)..addFont(rootBundle.load(path))).load();
    }
 });
 for(final (lang,width,selected) in [('en',390,0),('en',320,2),('fa',360,3),('ar',320,1),('en',430,4)]) {
 testWidgets('preview $width $lang',(tester) async {
   debugDisableShadows=false;
   await showTabs(tester,language: lang,width: width.toDouble(),scale: width==320 ? 1.6 : 1);
   await tester.tap(find.byType(NavigationDestination).at(selected));
   await tester.pumpAndSettle();
   final boundary = tester.renderObject<RenderRepaintBoundary>(find.byType(RepaintBoundary).first);
   await tester.runAsync(() async{
    final picture=ui.PictureRecorder();
    final canvas=Canvas(picture);
    final scene=await boundary.toImage(pixelRatio: 2);
    canvas.drawImage(scene, const Offset(0,-1456),Paint());
    final image=await picture.endRecording().toImage(width*2,232);
    final data=await image.toByteData(format:ui.ImageByteFormat.png);
    await File('/private/tmp/nojoom-dock-$lang-$width.png').writeAsBytes(data!.buffer.asUint8List());
   });
   debugDisableShadows=true;
 });
 }
}
