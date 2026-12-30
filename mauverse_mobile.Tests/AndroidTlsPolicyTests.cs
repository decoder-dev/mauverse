using System.Security.Cryptography;
using System.Security.Cryptography.X509Certificates;
using System.Xml.Linq;

using Xunit;

namespace Mauverse.Mobile.Tests;

public sealed class AndroidTlsPolicyTests
{
    [Theory]
    [InlineData("isrg_root_x1.pem", "96BCEC06264976F37460779ACF28C5A7CFE8A3C0AAE11A8FFCEE05C0BDDF08C6")]
    [InlineData("lets_encrypt_yr2.pem", "238B85A0099C65B970477D5724F1A1D475CE5058CFFE4EFA8733899BDB863C47")]
    public void BundledTrustAnchorsMatchApprovedCertificates(string fileName, string fingerprint)
    {
        using var certificate = LoadCertificate(fileName);

        Assert.Equal(fingerprint, certificate.GetCertHashString(HashAlgorithmName.SHA256));
    }

    [Fact]
    public void YR2CompatibilityAnchorHasRotationBudget()
    {
        using var certificate = LoadCertificate("lets_encrypt_yr2.pem");

        Assert.True(
            certificate.NotAfter.ToUniversalTime() > DateTime.UtcNow.AddDays(90),
            "Rotate or remove the YR2 compatibility anchor at least 90 days before expiry.");
    }

    [Fact]
    public void YR2ChainsToExistingIsrgRootX1()
    {
        using var root = LoadCertificate("isrg_root_x1.pem");
        using var crossSignedRoot = LoadCertificate("root_yr_by_x1.pem");
        using var intermediate = LoadCertificate("lets_encrypt_yr2.pem");
        using var chain = new X509Chain();
        Assert.Equal("072639D0B140D5BFFAE16AD9C3F6CC6086040621F51EE61A6D46A8915C07CF76",
            crossSignedRoot.GetCertHashString(HashAlgorithmName.SHA256));
        chain.ChainPolicy.TrustMode = X509ChainTrustMode.CustomRootTrust;
        chain.ChainPolicy.CustomTrustStore.Add(root);
        chain.ChainPolicy.ExtraStore.Add(crossSignedRoot);
        // Offline fixture only: Android's real HTTPS validation is unchanged.
        chain.ChainPolicy.RevocationMode = X509RevocationMode.NoCheck;
        chain.ChainPolicy.DisableCertificateDownloads = true;
        Assert.True(chain.Build(intermediate));
        Assert.Equal(3, chain.ChainElements.Count);
        Assert.Equal(root.Thumbprint, chain.ChainElements[2].Certificate.Thumbprint);
    }

    [Fact]
    public void ApiTrustPolicyIsHttpsOnlyAndDomainScoped()
    {
        var document = XDocument.Load(GetTlsPath("network_security_config.xml"));
        var domainConfig = Assert.Single(document.Descendants("domain-config"));
        var domain = Assert.Single(domainConfig.Elements("domain"));
        var trustSources = domainConfig
            .Descendants("certificates")
            .Select(element => (string?)element.Attribute("src"))
            .ToHashSet(StringComparer.Ordinal);

        Assert.Equal("false", (string?)domainConfig.Attribute("cleartextTrafficPermitted"));
        Assert.Equal("app.mauniver.ru", domain.Value);
        Assert.Equal("false", (string?)domain.Attribute("includeSubdomains"));
        Assert.Equal(
            new HashSet<string?> { "system", "@raw/isrg_root_x1", "@raw/lets_encrypt_yr2" },
            trustSources);
    }

    private static X509Certificate2 LoadCertificate(string fileName) =>
        X509Certificate2.CreateFromPem(File.ReadAllText(GetTlsPath(fileName)));

    private static string GetTlsPath(string fileName) =>
        Path.Combine(AppContext.BaseDirectory, "Tls", fileName);
}
