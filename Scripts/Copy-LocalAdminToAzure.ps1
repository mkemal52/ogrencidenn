<#
.SYNOPSIS
    Yerel MakuPazarDB içindeki yönetici hesabını (hash dahil, şifreyi ekrana yazdırmadan)
    Azure SQL veritabanına parametreli ve güvenli olarak aktarır.

.EXAMPLE
    .\Scripts\Copy-LocalAdminToAzure.ps1 -Server "ogrencidenn-sql-8530-3072.database.windows.net" -Password "SQL_SIFREN"
#>
param(
    [Parameter(Mandatory = $true)]
    [string]$Server,

    [string]$Database = "OgrencidennDB",

    [string]$Username = "sqladmin",

    [Parameter(Mandatory = $true)]
    [string]$Password,

    [string]$AdminOgrenciNo = "ünyeli"
)

$ErrorActionPreference = "Stop"

$localConnStr = "Server=(localdb)\MSSQLLocalDB;Database=MakuPazarDB;Integrated Security=True;TrustServerCertificate=True;"
$azureConnStr = "Server=tcp:$Server,1433;Initial Catalog=$Database;Persist Security Info=False;User ID=$Username;Password=$Password;MultipleActiveResultSets=False;Encrypt=True;TrustServerCertificate=False;Connection Timeout=30;"

$localConn = New-Object System.Data.SqlClient.SqlConnection $localConnStr
try {
    $localConn.Open()
    $readCmd = $localConn.CreateCommand()
    $readCmd.CommandText = @"
SELECT TOP 1
    OgrenciNo,
    AdSoyad,
    Eposta,
    SifreHash,
    Universite,
    Bolum,
    Rol,
    ProfilFotoYolu
FROM dbo.Kullanicilar
WHERE Rol = N'Yonetici'
  AND OgrenciNo = @OgrenciNo;
"@
    [void]$readCmd.Parameters.Add("@OgrenciNo", [System.Data.SqlDbType]::NVarChar, 20)
    $readCmd.Parameters["@OgrenciNo"].Value = $AdminOgrenciNo

    $reader = $readCmd.ExecuteReader()
    if (-not $reader.Read()) {
        $reader.Close()
        throw "Yerel MakuPazarDB içinde yönetici hesabı bulunamadı: $AdminOgrenciNo"
    }

    $ogrenciNo      = [string]$reader["OgrenciNo"]
    $adSoyad        = [string]$reader["AdSoyad"]
    $eposta         = [string]$reader["Eposta"]
    $sifreHash      = [string]$reader["SifreHash"]
    $universite     = [string]$reader["Universite"]
    $bolum          = [string]$reader["Bolum"]
    $rol            = [string]$reader["Rol"]
    $profilFotoYolu = if ($reader.IsDBNull($reader.GetOrdinal("ProfilFotoYolu"))) { $null } else { [string]$reader["ProfilFotoYolu"] }
    $reader.Close()
}
finally {
    if ($localConn.State -eq "Open") { $localConn.Close() }
    $localConn.Dispose()
}

$azureConn = New-Object System.Data.SqlClient.SqlConnection $azureConnStr
try {
    $azureConn.Open()
    $writeCmd = $azureConn.CreateCommand()
    $writeCmd.CommandText = @"
IF EXISTS (SELECT 1 FROM dbo.Kullanicilar WHERE Eposta = @Eposta OR OgrenciNo = @OgrenciNo)
BEGIN
    UPDATE dbo.Kullanicilar
    SET OgrenciNo            = @OgrenciNo,
        AdSoyad              = @AdSoyad,
        SifreHash            = @SifreHash,
        Universite           = @Universite,
        Bolum                = @Bolum,
        Rol                  = N'Yonetici',
        ProfilFotoYolu       = @ProfilFotoYolu,
        AktifMi              = 1,
        EpostaDogrulandiMi   = 1,
        BasarisizGirisSayisi = 0,
        KilitBitisTarihiUtc  = NULL
    WHERE Eposta = @Eposta OR OgrenciNo = @OgrenciNo;
END
ELSE
BEGIN
    INSERT INTO dbo.Kullanicilar
    (
        OgrenciNo,
        AdSoyad,
        Eposta,
        SifreHash,
        Universite,
        Bolum,
        Rol,
        ProfilFotoYolu,
        AktifMi,
        EpostaDogrulandiMi,
        BasarisizGirisSayisi,
        KilitBitisTarihiUtc
    )
    VALUES
    (
        @OgrenciNo,
        @AdSoyad,
        @Eposta,
        @SifreHash,
        @Universite,
        @Bolum,
        N'Yonetici',
        @ProfilFotoYolu,
        1,
        1,
        0,
        NULL
    );
END
"@
    [void]$writeCmd.Parameters.Add("@OgrenciNo", [System.Data.SqlDbType]::NVarChar, 20)
    [void]$writeCmd.Parameters.Add("@AdSoyad", [System.Data.SqlDbType]::NVarChar, 120)
    [void]$writeCmd.Parameters.Add("@Eposta", [System.Data.SqlDbType]::NVarChar, 150)
    [void]$writeCmd.Parameters.Add("@SifreHash", [System.Data.SqlDbType]::NVarChar, 256)
    [void]$writeCmd.Parameters.Add("@Universite", [System.Data.SqlDbType]::NVarChar, 150)
    [void]$writeCmd.Parameters.Add("@Bolum", [System.Data.SqlDbType]::NVarChar, 120)
    [void]$writeCmd.Parameters.Add("@ProfilFotoYolu", [System.Data.SqlDbType]::NVarChar, 500)

    $writeCmd.Parameters["@OgrenciNo"].Value      = $ogrenciNo
    $writeCmd.Parameters["@AdSoyad"].Value        = $adSoyad
    $writeCmd.Parameters["@Eposta"].Value         = $eposta
    $writeCmd.Parameters["@SifreHash"].Value      = $sifreHash
    $writeCmd.Parameters["@Universite"].Value     = $universite
    $writeCmd.Parameters["@Bolum"].Value          = $bolum
    $writeCmd.Parameters["@ProfilFotoYolu"].Value = if ($null -eq $profilFotoYolu) { [DBNull]::Value } else { $profilFotoYolu }

    [void]$writeCmd.ExecuteNonQuery()
    Write-Host "Yönetici hesabı Azure SQL'e aktarıldı: $ogrenciNo ($eposta)" -ForegroundColor Green
}
finally {
    if ($azureConn.State -eq "Open") { $azureConn.Close() }
    $azureConn.Dispose()
}
