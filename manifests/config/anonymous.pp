# @summary Manage if anonymous user have access to nexus repository manager
#
# Anonymous requests run as the user `user_id`, with its roles: set `roles` to state what anonymous
# reads. Keep the built-in `anonymous` user and change its roles rather than pointing `user_id` at
# another user: Nexus then refuses the anonymous Docker bearer tokens (401). Docker's classic image
# store (overlay2) asks for such a token before every pull, so it can no longer pull anonymously, even
# from a public proxy, while the clients that ask without a token (the containerd image store) still can.
#
# @param enabled
#   Enable if anonymous/not logged in user have access to nexus repository manager.
# @param user_id
#   The nexus repository manager user id/name used to determine access. Keep `anonymous` (see above).
# @param realm_name
#   Realm name used for anonymous user.
# @param roles
#   The roles of the user `user_id`, which must exist (the built-in `anonymous` does). Only its roles
#   are managed: its names, email address, status and password stay as they are, and no password is
#   needed (nobody logs in as `anonymous`). The nexus_role resources of the catalog it names are
#   applied before. At least one role; left out, the user is not managed. Do not set it when the
#   catalog declares a nexus_user for `user_id` already (a duplicate declaration): give that one the
#   roles. The user is not contained in Class['nexus'], so its roles may be applied after that class.
#
# @example With the defaults
#   include nexus::config::anonymous
#
# @example Anonymous reads the Docker Hub proxy only
#   nexus_role { 'anonymous-public':
#     privileges => [
#       'nx-healthcheck-read',
#       'nx-search-read',
#       'nx-repository-view-docker-docker-hub-browse',
#       'nx-repository-view-docker-docker-hub-read',
#     ],
#     roles      => [],
#   }
#
#   class { 'nexus::config::anonymous':
#     enabled => true,
#     roles   => ['anonymous-public'],
#   }
#
class nexus::config::anonymous (
  Boolean $enabled = false,
  String[1] $user_id = 'anonymous',
  String[1] $realm_name = 'NexusAuthorizingRealm',
  Optional[Array[String[1], 1]] $roles = undef,
) {
  nexus_setting { 'security/anonymous':
    attributes => {
      'enabled'   => $enabled,
      'userId'    => $user_id,
      'realmName' => $realm_name,
    },
  }

  # The user comes after its roles (autorequire), which a manifest may apply after Class['nexus']: it
  # is declared in a class of its own, included and not contained, so that this makes no cycle.
  if $roles {
    include nexus::config::anonymous::user
  }
}
