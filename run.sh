#!/bin/bash
# Builds, installs to /Applications as a real .app bundle, and launches it.
# (A bare SwiftPM binary cannot get Location permission, so SSIDs would be hidden.)
exec "$(dirname "$0")/build_app.sh"
