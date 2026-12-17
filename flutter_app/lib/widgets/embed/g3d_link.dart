/// Sends messages to the 3D room page once it is there.
class G3dLink {
  void Function(Map msg)? _send;
  void attach(void Function(Map msg)? f) => _send = f;
  bool get attached => _send != null;
  void send(Map msg) => _send?.call(msg);
}
