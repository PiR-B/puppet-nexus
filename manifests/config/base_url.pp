# @summary Manage the base url of nexus repository manager
#
# The url Nexus uses for the links it makes (the url of a repository in the rest api, in the web
# interface, in some redirects): behind a reverse proxy, the public url rather than the one Nexus
# listens on.
#
# @param url
#   The public url of Nexus, like https://nexus.example.com. Not managed when undef.
#
# @example In Hiera
#   nexus::config::base_url::url: 'https://nexus.example.com'
#
class nexus::config::base_url (
  Optional[Stdlib::HTTPUrl] $url = undef,
) {
  if $url {
    nexus_capability { 'baseurl':
      properties => { 'url' => $url },
    }
  }
}
