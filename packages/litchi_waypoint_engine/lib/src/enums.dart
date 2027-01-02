enum RotationDirection { clockwise, counterClockwise }

enum GimbalMode { disabled, focusPoi, interpolate }

/// What an altitude is measured from. Litchi has no mean sea level option.
enum AltitudeMode { aboveTakeoff, aboveGround }

enum ActionType {
  stayFor,
  takePhoto,
  startRecording,
  stopRecording,
  rotateAircraft,
  tiltCamera
}
