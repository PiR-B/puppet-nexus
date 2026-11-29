# @summary
#   Manage the roles of the user anonymous requests run as
#
# Included, not contained, by nexus::config::anonymous: the user comes after the roles it names
# (autorequire), and a manifest often applies these roles after Class['nexus'] (for example with
# `require => Class['nexus']`). Contained in Class['nexus'], the user would make that a dependency
# cycle. It still comes after the rest api is ready (see the class nexus).
#
# @api private
#
class nexus::config::anonymous::user {
  assert_private()

  nexus_user { $nexus::config::anonymous::user_id:
    ensure => 'present',
    roles  => $nexus::config::anonymous::roles,
  }
}
