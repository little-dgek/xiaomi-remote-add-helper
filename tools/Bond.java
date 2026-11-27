import android.bluetooth.*;
import android.os.Looper;
public class Bond {
  public static void main(String[] a) throws Exception {
    Looper.prepareMainLooper();
    BluetoothAdapter ad = BluetoothAdapter.getDefaultAdapter();
    System.out.println("adapter=" + ad + " enabled=" + (ad != null && ad.isEnabled()));
    BluetoothDevice d = ad.getRemoteDevice(a[0]);
    System.out.println("state before=" + d.getBondState() + " type=" + d.getType() + " name=" + d.getName());
    boolean ok = (Boolean) BluetoothDevice.class.getMethod("createBond", int.class).invoke(d, 2);
    System.out.println("createBond=" + ok);
    for (int i = 0; i < 30; i++) { Thread.sleep(1000); System.out.println(i + " bond=" + d.getBondState()); if (d.getBondState()==12) break; }
  }
}
