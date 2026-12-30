using System.Text.Json;
using System.Text.Json.Serialization;
using Microsoft.Data.SqlClient;

namespace MakuPazar.Core.Services;

/// <summary>
/// Veritabanından <see cref="DateTimeKind.Unspecified"/> olarak okunan tarih/saat değerlerini
/// sunucunun UTC farkına göre ISO-8601 UTC ("...Z") biçiminde serileştirir.
/// Böylece Azure SQL (UTC) ve yerel SQL Server (ör. UTC+3) ortamlarının ikisinde de
/// tarayıcı ve mobil istemciler saatleri kullanıcının yerel saat diliminde doğru gösterir.
/// </summary>
public sealed class VeritabaniTarihJsonDonusturucu : JsonConverter<DateTime>
{
    private readonly TimeSpan _veritabaniUtcFarki;

    public VeritabaniTarihJsonDonusturucu(TimeSpan veritabaniUtcFarki)
    {
        _veritabaniUtcFarki = veritabaniUtcFarki;
    }

    public static TimeSpan VeritabaniUtcFarkiniCoz(string baglantiCumlesi)
    {
        if (!string.IsNullOrWhiteSpace(baglantiCumlesi) &&
            baglantiCumlesi.Contains(".database.windows.net", StringComparison.OrdinalIgnoreCase))
        {
            return TimeSpan.Zero;
        }

        try
        {
            var builder = new SqlConnectionStringBuilder(baglantiCumlesi)
            {
                ConnectTimeout = 3
            };
            using var conn = new SqlConnection(builder.ConnectionString);
            conn.Open();
            using var cmd = new SqlCommand(
                "SELECT DATEDIFF(MINUTE, SYSUTCDATETIME(), SYSDATETIME());",
                conn);
            cmd.CommandTimeout = 3;
            object? result = cmd.ExecuteScalar();
            if (result is not null && result is not DBNull)
            {
                return TimeSpan.FromMinutes(Convert.ToInt32(result));
            }
        }
        catch
        {
            // Bağlantı başlangıçta kurulamazsa işletim sistemi yerel saat farkına düş.
        }

        return TimeZoneInfo.Local.GetUtcOffset(DateTime.UtcNow);
    }

    public override DateTime Read(ref Utf8JsonReader reader, Type typeToConvert, JsonSerializerOptions options)
        => reader.GetDateTime();

    public override void Write(Utf8JsonWriter writer, DateTime value, JsonSerializerOptions options)
    {
        DateTime utc = value.Kind switch
        {
            DateTimeKind.Utc => value,
            DateTimeKind.Local => value.ToUniversalTime(),
            _ => DateTime.SpecifyKind(value - _veritabaniUtcFarki, DateTimeKind.Utc)
        };

        writer.WriteStringValue(utc);
    }
}
