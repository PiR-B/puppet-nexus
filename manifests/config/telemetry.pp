# @summary Acknowledge the mandatory telemetry of nexus repository manager
#
# Newer Nexus versions send telemetry that cannot be turned off, and report the "Baseline Telemetry"
# status check (/service/rest/v1/status/check) as unhealthy until an administrator acknowledges it.
# With acknowledge set to true, Puppet records that acknowledgement on your behalf. With false (the
# default), nothing is managed.
#
# @param acknowledge
#   Acknowledge that the telemetry is mandatory.
#
# @example In Hiera
#   nexus::config::telemetry::acknowledge: true
#
class nexus::config::telemetry (
  Boolean $acknowledge = false,
) {
  if $acknowledge {
    nexus_telemetry_acknowledgement { 'mandatory':
      acknowledged => true,
    }
  }
}
