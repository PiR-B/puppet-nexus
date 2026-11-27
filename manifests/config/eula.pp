# @summary Accept the end user license agreement of the community edition
#
# The community edition answers every download and upload with 403 until its end user license
# agreement (https://links.sonatype.com/products/nxrm/ce-eula) is accepted. With accept set to true,
# Puppet accepts it on your behalf: set it only if you agree to that agreement. With false (the
# default), nothing is managed, and an agreement accepted in the web interface stays accepted.
#
# @param accept
#   Accept the end user license agreement.
#
# @example In Hiera, once you agreed to the end user license agreement
#   nexus::config::eula::accept: true
#
class nexus::config::eula (
  Boolean $accept = false,
) {
  if $accept {
    nexus_eula { 'community':
      accepted => true,
    }
  }
}
