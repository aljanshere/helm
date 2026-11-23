/// The `eventSourceUserData` value on every scroll event Helm posts, so Helm's own tap passes them and the verify
/// driver can tell them apart. The bytes spell "HELM".
public enum ScrollMarker {
    public static let value: Int64 = 0x48_45_4C_4D
}
