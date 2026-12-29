import 'package:flutter/material.dart';

/// Opens [image] over everything, zoomable, with a close button.
Future<void> showFullScreenPhoto(BuildContext context, ImageProvider image) =>
    showDialog<void>(
      context: context,
      builder: (BuildContext context) => Dialog.fullscreen(
        backgroundColor: Colors.black,
        child: Stack(
          children: <Widget>[
            Positioned.fill(
              child: InteractiveViewer(
                maxScale: 5,
                child: Center(child: Image(image: image)),
              ),
            ),
            PositionedDirectional(
              top: MediaQuery.paddingOf(context).top + 8,
              end: 8,
              child: IconButton(
                tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close_rounded, color: Colors.white),
              ),
            ),
          ],
        ),
      ),
    );
