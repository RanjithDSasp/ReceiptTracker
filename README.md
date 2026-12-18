# Receipt Tracker

**Snap a receipt. Discover your spending story.**

Choose **Scan a receipt** on the desktop homepage to select a JPEG or PNG. Use the receipt arrows to browse trips, or select a card to open the category breakdown, price chart or receipt details.

## Architecture

- [iPhone connection and upload flow (four-page PDF)](System%20Design/Phone%20Architecture.pdf)
- [Windows application and data flow](System%20Design/Architecture.png)
- [Editable diagrams and PDF (ZIP)](System%20Design/Receipt%20Tracker%20-%20Phone%20Architecture.zip)

![How the iPhone connects to the Windows app](System%20Design/Phone%20Architecture.png)

## Getting started

Mode 1 is offline by default. For Mode 2, open **Mobile setup** once and use **Connect iPhone** only when needed. See [Mobile setup and privacy](MOBILE.md).

Double-click **Start Receipt Tracker.cmd** to open the desktop dashboard. Launching again brings the same window forward and scans for changes. Minimize it to keep watching for receipts. Close it to stop. The app uses the installed Microsoft Edge WebView2 Runtime and bundled x64 controls (1.0.3537.50, license in WebView). Dashboard.html remains a separate read-only snapshot for viewing in a browser.

## Add or correct a receipt

1. Put a JPEG or PNG in Receipts. Make sure the image is available locally. The tracker checks every three seconds and waits for two matching checks before importing. Use **Scan now** to retry.
2. Select **Review or edit** on the dashboard, then choose a receipt from the list. **Needs review** means the receipt is excluded from spending until you save it. Select Cub, MN, Target, MN or Walmart, CO. Check yellow rows, which include unfamiliar products or uncertain amounts. Blank prices need manual entry. Check the original photo carefully, since suggested lines may be missing or inaccurate.
3. Enter the date, tax and printed total. Use dollars for prices and discounts. Enter a positive discount for the entire line. Use the blank row to add items. Select a row header and press Delete to remove a line. Only enter product names in the item column.
4. Save when the amounts balance. Corrections are stored in tracker.sqlite and take priority over future scans and the original review CSV files. After a successful save or import, the tracker moves the photo and recognized copies to Receipts\Reviewed. Photos awaiting review stay directly in Receipts. Keep both folders together. Review or edit can reopen saved photos. If a file is locked, close it and click Scan now. Removing a photo does not remove its purchase history.
5. The dashboard refreshes automatically. If Purchases.csv was open in Excel, close it and click Scan now.

## Dashboard

Select a year to reveal months, then a month to reveal purchase dates. The store and date controls apply throughout. Daily, Monthly and Yearly group the chart by periods with purchases.

Search by item name or receipt abbreviation in the chart or click a name on the Items tab to see its unit price or spending. Choose All items to return to the full bill including tax. Category and product amounts exclude tax. Expand a receipt date to inspect each line.

Import.ps1 rebuilds the dashboard from SQLite after each run. To rebuild just the dashboard, run `powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\BuildDashboard.ps1`. The CSV export link uses Purchases.csv in the same directory.

Open Purchases.csv for a chronological list of purchases. NetUSD includes item discounts and excludes tax. UnitPriceUSD is the printed price before discounts. Each means one scanned unit or package. Some abbreviated product descriptions have been interpreted.

## Command-line import and checks

Run these commands in Windows PowerShell from the project directory with English Windows OCR installed.

~~~powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Import.ps1
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Test.ps1
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\TestMonitor.ps1
~~~

The importer scans Receipts for JPEG and PNG images when run. It skips identical files by SHA-256, including renamed copies. A different photo of the same transaction has a different hash. Close Purchases.csv before importing because the importer rebuilds it from tracker.sqlite.


## Local data and optional dependencies

Start with an empty Receipts folder. The review CSV files contain headers only. Keep personal records and generated reports out of source control. Price history groups known label variants by product and unit. Receipt detail retains the original names.

For optional mobile setup, unpack Posh-ACME 4.37.0 from PowerShell Gallery into the acme folder so acme\Posh-ACME.psd1 exists. Offline tracking needs no ACME module.

