# @summary Manage the protection against server side request forgery
#
# Newer Nexus versions refuse to connect to a private or a loopback address on behalf of a
# setting, like an SMTP server on the local network (see nexus::config::email), unless the
# address or the host name is allowed here. This class is not included by nexus::config: include
# it, and set its parameters in Hiera, on a Nexus version that has this setting. Its setting is
# applied before the other settings (the email one included, in Class['nexus']), the LDAP servers,
# the capabilities and the webhooks: do not order Class['nexus'] before this class.
#
# @param enabled
#   Refuse the private and loopback addresses that are not allowed.
# @param allowed_ips
#   The addresses allowed (IPv4 or IPv6), one by one: Nexus 3.98 stores a range or a pattern but does
#   not apply it.
# @param allowed_domains
#   The host names allowed, like smtp.example.com.
#
# @example Allow the SMTP relay of the local network
#   class { 'nexus::config::ssrf_protection':
#     allowed_domains => ['smtp.example.com'],
#   }
#
class nexus::config::ssrf_protection (
  Boolean $enabled = true,
  Array[Pattern[/\A[0-9A-Fa-f:.]+\z/]] $allowed_ips = [],
  Array[Stdlib::Host] $allowed_domains = [],
) {
  nexus_setting { 'security/ssrf-protection':
    attributes => {
      'enabled'        => $enabled,
      'allowedIPs'     => $allowed_ips,
      'allowedDomains' => $allowed_domains,
    },
    unordered  => ['allowedIPs', 'allowedDomains'],
  }
}
