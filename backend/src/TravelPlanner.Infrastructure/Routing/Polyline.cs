namespace TravelPlanner.Infrastructure.Routing;

/// <summary>Decodifica le polyline codificate (Google): precisione 6 per Valhalla, 5 per OpenTripPlanner.</summary>
public static class Polyline
{
    public static double[][] Decode(string? encoded, int precision)
    {
        if (string.IsNullOrEmpty(encoded))
            return [];

        var factor = Math.Pow(10, precision);
        var points = new List<double[]>();
        int index = 0, lat = 0, lon = 0;
        while (index < encoded.Length)
        {
            lat += NextValue(encoded, ref index);
            lon += NextValue(encoded, ref index);
            points.Add([Math.Round(lat / factor, 6), Math.Round(lon / factor, 6)]);
        }
        return points.ToArray();
    }

    private static int NextValue(string encoded, ref int index)
    {
        int result = 0, shift = 0, b;
        do
        {
            b = encoded[index++] - 63;
            result |= (b & 0x1F) << shift;
            shift += 5;
        } while (b >= 0x20 && index < encoded.Length);
        return (result & 1) != 0 ? ~(result >> 1) : result >> 1;
    }
}
