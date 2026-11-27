# @summary Manage the outbound http client of nexus repository manager
#
# Every proxy repository fetches from its remote with these settings: a forward proxy for http and
# https, the hosts reached without it, the timeout and the retries. This class is not included by
# nexus::config: include it, and set its parameters in Hiera to manage them; once included, a
# setting changed in the web interface is set back.
#
# A password of the proxy is sent with every change but never compared nor shown: Nexus returns it
# masked. A new one is sent with the next change of another setting.
#
# @param http_proxy
#   The proxy for http remotes: host and port, and a username and a password if it asks for them.
#   Give the whole hash as Sensitive to keep the password out of the catalog PuppetDB stores.
# @param https_proxy
#   The proxy for https remotes, which most remotes are: set it too when they must go through a proxy.
# @param non_proxy_hosts
#   The hosts reached without the proxy, like *.example.com or 192.0.2.10.
# @param timeout
#   How long to wait for a remote, in seconds.
# @param retries
#   How many times to retry after a connection or a socket timeout.
# @param user_agent
#   Appended to the user agent Nexus sends.
#
# @example Through the forward proxy of the network, but for the internal hosts
#   class { 'nexus::config::http':
#     http_proxy      => { 'host' => 'proxy.example.com', 'port' => 3128 },
#     non_proxy_hosts => ['*.example.com'],
#   }
#
class nexus::config::http (
  Optional[Variant[Nexus::Proxy, Sensitive[Nexus::Proxy]]] $http_proxy = undef,
  Optional[Variant[Nexus::Proxy, Sensitive[Nexus::Proxy]]] $https_proxy = undef,
  Array[String[1]] $non_proxy_hosts = [],
  Integer[1, 3600] $timeout = 20,
  Integer[0, 10] $retries = 2,
  String $user_agent = '', # lint:ignore:params_empty_string_assignment
) {
  # Nexus takes and returns every field, empty strings for what is not set, the port as a
  # string and a set password masked as ****
  $proxies = { 'httpProxy' => unwrap($http_proxy), 'httpsProxy' => unwrap($https_proxy) }.map |$key, $proxy| {
    $auth = $proxy and $proxy['username']
    $settings = {
      'enabled'  => $proxy != undef,
      'host'     => if $proxy { $proxy['host'] } else { '' },
      'port'     => if $proxy { String($proxy['port']) } else { '' },
      'authInfo' => {
        'enabled'    => $auth,
        'username'   => if $auth { $proxy['username'] } else { '' },
        'password'   => if $auth and $proxy['password'] { '****' } else { '' },
        'ntlmHost'   => '',
        'ntlmDomain' => '',
      },
    }
    [$key, $settings]
  }.convert_to(Hash)

  $passwords = { 'httpProxy' => unwrap($http_proxy), 'httpsProxy' => unwrap($https_proxy) }.filter |$key, $proxy| {
    $proxy and $proxy['username'] and $proxy['password']
  }.map |$key, $proxy| {
    $secret = { 'authInfo' => { 'password' => unwrap($proxy['password']) } }
    [$key, $secret]
  }.convert_to(Hash)

  nexus_setting { 'http':
    attributes => {
      'nonProxyHosts' => $non_proxy_hosts,
      'userAgent'     => $user_agent,
      'timeout'       => $timeout,
      'retries'       => $retries,
    } + $proxies,
    secrets    => if $passwords.empty { undef } else { Sensitive($passwords) },
    unordered  => ['nonProxyHosts'],
  }
}
