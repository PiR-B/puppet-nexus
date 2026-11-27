# @summary Manage the active security realms of nexus repository manager
#
# @param active
#   The realms to activate, in the order Nexus asks them; the realms not listed are deactivated.
#   The ids are those of the rest api endpoint /v1/security/realms/available, like
#   NexusAuthenticatingRealm, DockerToken (Docker bearer token, needed for anonymous docker pull)
#   or LdapRealm. Not managed when undef. Keep NexusAuthenticatingRealm: Puppet logs in to the rest
#   api as a local user, and without that realm every later change is refused.
#
# nexus::config includes this class: set the realms in Hiera.
#
# @example Activate the local, Docker bearer token and LDAP realms (Hiera)
#   nexus::config::realms::active:
#     - NexusAuthenticatingRealm
#     - DockerToken
#     - LdapRealm
#
class nexus::config::realms (
  Optional[Array[String[1], 1]] $active = undef,
) {
  if $active {
    nexus_setting { 'security/realms/active':
      attributes => $active,
    }
  }
}
