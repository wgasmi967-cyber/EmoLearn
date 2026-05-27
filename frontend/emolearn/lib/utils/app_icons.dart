import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

class AppIcons {
  const AppIcons._();

  static Widget get logo =>
      SvgPicture.asset('assets/emolearn.svg', fit: BoxFit.contain);
}
