import 'package:flutter/material.dart';
import 'package:neom_core/ui/deferred_loader.dart';
import 'package:neom_core/utils/constants/app_route_constants.dart';
import 'package:sint/sint.dart';

import 'ui/freebook_detail_page.dart' deferred as freebook_detail;
import 'ui/freebooks_home_page.dart' deferred as freebooks_home;

class FreebooksRoutes {
  static final List<SintPage<dynamic>> routes = [
    SintPage(
      name: AppRouteConstants.freebooks,
      page: () => DeferredLoader(
        freebooks_home.loadLibrary,
        () => freebooks_home.FreebooksHomePage(),
      ),
      transition: Transition.downToUp,
    ),
    ..._sharedRoutes,
  ];

  /// Routes with an injected sidebar widget for EMXI's wide web layout.
  static List<SintPage<dynamic>> routesWithSidebar(
    Widget Function() sidebarBuilder,
  ) =>
      [
        SintPage(
          name: AppRouteConstants.freebooks,
          page: () => DeferredLoader(
            freebooks_home.loadLibrary,
            () => freebooks_home.FreebooksHomePage(sidebar: sidebarBuilder()),
          ),
          transition: Transition.downToUp,
        ),
        ..._sharedRoutes,
      ];

  static final List<SintPage<dynamic>> _sharedRoutes = [
    SintPage(
      name: AppRouteConstants.freebookDetails,
      page: () => DeferredLoader(
        freebook_detail.loadLibrary,
        () => freebook_detail.FreebookDetailPage(),
      ),
      transition: Transition.zoom,
    ),
  ];
}
