# Receipt Tracker on Windows

## Mode 1 · Offline

Open **Start Receipt Tracker.cmd** from the extracted project directory. The tracker starts with mobile uploads off. It displays the dashboard in a single desktop window and watches the local Receipts directory. No registration, certificate, Internet connection or listening port is required by the tracker in this mode. Browser extensions, Windows and third-party backup software operate independently.

## One-time mobile setup

Only do this if you want iPhone uploads. The laptop and phone must be on your own trusted home network. Do not set a guest, hotel or shared network to Private.

1. On Windows go to Settings > Network & internet > Wi-Fi > your home connection (or Ethernet). Check that the network profile is **Private**. This changes how Windows treats the entire network. Leave it Public if it is not trusted. Use one active physical home connection. A router DHCP reservation for your laptop avoids address changes.
2. In your browser register one dedicated random subdomain at https://www.duckdns.org/. Avoid your name and location. Use a dedicated account if possible. The account token can control other names in that account. Registration can initially point to your public IP. Do not open router ports or use a tunnel.
3. In the Windows tracker window click **Mobile setup**. Enter just the subdomain and token there. Never paste your token into chat. Check the Let's Encrypt agreement at https://letsencrypt.org/repository/ and only accept it if you agree. Click **Configure HTTPS**. Allow a few minutes. This updates the DuckDNS record to the laptop's private IP, checks local DNS, and requests a certificate using DNS validation. No receipt content is used. Your DNS provider sees the record, account and request metadata. The hostname is public in certificate logs. DNS lookups can be visible to resolvers.
4. If the address does not resolve locally, allow time for cached records to expire. Some routers or DNS resolvers block public names with private answers. Use a trusted local DNS override for this exact name and laptop address if supported. Do not disable router protections globally or use a public IP. Use the same Wi-Fi and compatible DNS resolution on the phone.
5. After certificate setup, **Allow home uploads in Firewall** offers a separate optional Windows administrator prompt. The persistent inbound rule is restricted to Windows PowerShell, TCP 49443, the configured local IP, Private profile and local subnets. It does not start a server. Do not grant a broader Windows PowerShell exception if asked. Remove the rule using Windows Defender Firewall with Advanced Security > Inbound Rules > Receipt Tracker phone upload if you stop using mobile uploads or the laptop address changes.
6. The certificate goes in Current User > Personal on Windows. No profile, app or certificate is installed on iPhone. Treat %LOCALAPPDATA%\ReceiptTrackerMobile as sensitive. It contains setup data and the Posh-ACME account, DNS plugin settings and certificate key files. Do not share or sync it. Use a protected Windows account. Renew by running setup again near expiry. There is no automatic DNS updater or renewal task. If network identity or IP changes, check the firewall rule and rerun setup.

## Mode 2 · Upload only when requested

1. Click **Connect iPhone** in the tracker window. DNS resolution and certificate validation can require Internet. Only the configured Private network and laptop IPv4 address are accepted.
2. Scan the QR with iPhone Camera within five minutes. Open in Safari and allow local network access if prompted. Never continue past a certificate warning. Do not share QR screenshots.
3. Match the six-character code displayed on both devices. Click **Approve matching code** only for your own phone. Disconnect if anything differs.
4. Choose a photo or use the camera. Check the preview, then tap **Upload receipt**. Safari converts supported images into a JPEG. If a photo cannot be read, use a JPEG. The server allows up to 15 MB and 16 megapixels, redraws pixels without source metadata, and saves only a generated filename in Receipts. Printed addresses and other printed details remain visible in the image. iPhone Photos and its cloud settings are separate from this app.
5. A saved photo may still need review. Use **Disconnect and return offline**, then check **Review or edit** on the dashboard. It refreshes automatically. Identical processed files are skipped. Different photos of the same purchase can still duplicate a transaction.
6. Disconnect from the laptop or phone when finished. Closing just the Safari tab does not stop the server. The tracker closes the listener on disconnect, network address change, failed network check, timeout or process exit. Limits are five minutes to pair and approve, ten minutes without a saved upload and thirty minutes total. Up to thirty new photos per session. The phone cannot open the dashboard, browse receipts or read the database. The hostname and certificate can still exist while the listener is off.

## Checks and dependencies

Run powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\TestMobile.ps1 for the isolated HTTPS test using a temporary local certificate and synthetic JPEG. It never registers DNS, contacts Let's Encrypt or changes the firewall. To check the listener in PowerShell use Get-NetTCPConnection -State Listen -LocalPort 49443 -ErrorAction SilentlyContinue. Expect no result when offline.

QR generation uses QRCoder 1.9.0 from NuGet, with its license in QRCoder-LICENSE.txt. Explicit certificate setup uses Posh-ACME 4.37.0 from PowerShell Gallery, including its bundled cryptography dependency. See https://poshac.me/docs/v4/Plugins/DuckDNS/ for the plugin and https://letsencrypt.org/docs/challenge-types/ for DNS verification.
If Windows returns no IP address, setup and Connect iPhone offer a Google DNS over HTTPS check for the DuckDNS hostname. This shares the hostname and public IP with Google. It does not change system DNS or send your token or photos. If declined, or if an address conflicts, uploads stay off. Safari still needs to resolve the hostname on its own.

In Connect iPhone, check **Remember for Connect iPhone** and click **Yes** to allow future Google DNS fallback for this hostname. Yes alone applies once. No or closing the prompt cancels upload. Only the approved hostname is stored in google-dns-host.txt in the local mobile settings folder. Windows DNS is always tried first and conflicting answers block uploads. Mobile setup and renewal still ask separately when needed. To revoke permission, choose **Mobile setup > Forget Google DNS permission**. No certificate renewal is required.

