if (-not ('ReceiptDb' -as [type])) {
Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public sealed class ReceiptDb : IDisposable {
    IntPtr db;
    [DllImport("winsqlite3", CharSet=CharSet.Unicode,ExactSpelling=true)]
    static extern int sqlite3_open16(string path, out IntPtr db);
    [DllImport("winsqlite3", CharSet=CharSet.Unicode,ExactSpelling=true)]
    static extern int sqlite3_prepare16_v2(IntPtr db,string sql,int len,out IntPtr stmt, IntPtr tail);
    [DllImport("winsqlite3")] static extern int sqlite3_step(IntPtr stmt);
    [DllImport("winsqlite3")] static extern int sqlite3_finalize(IntPtr stmt);
    [DllImport("winsqlite3")] static extern int sqlite3_close(IntPtr db);
    [DllImport("winsqlite3")] static extern IntPtr sqlite3_errmsg16(IntPtr db);
    [DllImport("winsqlite3")] static extern IntPtr sqlite3_column_text16(IntPtr stmt,int col);
    void Check(int code) {
        if(code!=0) throw new Exception(Marshal.PtrToStringUni(sqlite3_errmsg16(db)));
    }
    public ReceiptDb(string path) {Check(sqlite3_open16(path,out db));}
    public string Run(string sql) {
        IntPtr stmt;
        Check(sqlite3_prepare16_v2(db,sql,-1,out stmt,IntPtr.Zero));
        try {
            int rc=sqlite3_step(stmt);
            if(rc==100) return Marshal.PtrToStringUni(sqlite3_column_text16(stmt,0));
            if(rc!=101) Check(rc);
            return null;
        } finally {sqlite3_finalize(stmt);}
    }
    public void Dispose(){sqlite3_close(db);}
}
'@
}
function Initialize-Tables($db) {
    $db.Run('PRAGMA foreign_keys=ON')
    $db.Run('CREATE TABLE IF NOT EXISTS receipts(
        sha256 TEXT PRIMARY KEY, purchase_date TEXT NOT NULL, store TEXT, state TEXT,
        subtotal_cents INTEGER, tax_cents INTEGER, total_cents INTEGER, source TEXT,
        CHECK(subtotal_cents+tax_cents=total_cents))')
    $db.Run('CREATE TABLE IF NOT EXISTS items(
        receipt_id TEXT REFERENCES receipts(sha256) ON DELETE CASCADE,
        line INTEGER, item TEXT, category TEXT, quantity REAL, unit TEXT,
        unit_cents INTEGER, discount_cents INTEGER, net_cents INTEGER,
        PRIMARY KEY(receipt_id,line))')
}
function Save-Receipt($db,$receipt,$rows,$source) {
    $id=$receipt.sha256
    $date=$receipt.date
    $store=$receipt.store
    $state=$receipt.state
    $sub=[int]$receipt.subtotalCents
    $tax=[int]$receipt.taxCents
    $total=[int]$receipt.totalCents
    if ($id -notmatch '^[A-F0-9]{64}$' -or $date -notmatch '^\d{4}-\d\d-\d\d$' -or
        "$store, $state" -notin 'Cub, MN','Walmart, CO','Target, MN' -or !$rows.Count -or
        $sub -le 0 -or $tax -lt 0 -or $sub+$tax -ne $total) {throw 'Invalid receipt'}
    $db.Run("INSERT INTO receipts VALUES('$id','$date','$store','$state',$sub,$tax,$total,'$source')")
    $line=0
    $sum=0
    foreach ($r in $rows) {
        $line++
        $name=$r.item
        $unit=$r.unit
        $qty=[decimal]$r.quantity
        $price=[int]$r.unitCents
        $discount=[int]$r.discountCents
        $net=[int]$r.netCents
        if ($name -notmatch '^[A-Za-z0-9 ]+$' -or $unit -notin 'lb','each','unspecified' -or
            $qty -le 0 -or $price -le 0 -or $discount -lt 0 -or $net -lt 0 -or
            [math]::Round(($qty*$price),0,[MidpointRounding]::AwayFromZero)-$discount -ne $net) {
            throw "Check line $line on $date"
        }
        $sum+=$net
        $category=Get-ItemCategory $name
        $db.Run("INSERT INTO items VALUES('$id',$line,'$name','$category',$qty,'$unit',$price,$discount,$net)")
    }
    if ($sub -ne $sum) {throw "Item sum mismatch on $date"}
}

