using System.Runtime.InteropServices;

namespace Yapyrus;

/// Asks Windows which connections this app has open to other computers.
static class Network
{
    [DllImport("iphlpapi")] static extern uint GetExtendedTcpTable(nint table, ref int size, bool sorted, int family, int kind, uint reserved);

    public static int Connections() { try { return Count(2, 24, 20, 12, 4) + Count(23, 56, 52, 24, 16); } catch (Exception) { return 0; } }

    /// Each row lists the addresses and the app it belongs to. Ones to this same PC don't count.
    static int Count(int family, int row, int owner, int remote, int length)
    {
        var size = 0;
        GetExtendedTcpTable(0, ref size, false, family, 4, 0);
        if (size == 0) return 0;
        var table = Marshal.AllocHGlobal(size);
        try
        {
            if (GetExtendedTcpTable(table, ref size, false, family, 4, 0) != 0) return 0;
            var found = 0;
            for (var i = 0; i < Marshal.ReadInt32(table); i++)
            {
                var at = table + 4 + i * row;
                if (Marshal.ReadInt32(at + owner) != Environment.ProcessId) continue;
                var address = new byte[length];
                Marshal.Copy(at + remote, address, 0, length);
                if (!System.Net.IPAddress.IsLoopback(new(address))) found++;
            }
            return found;
        }
        finally { Marshal.FreeHGlobal(table); }
    }
}
