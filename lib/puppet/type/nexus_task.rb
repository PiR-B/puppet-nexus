# frozen_string_literal: true

require 'puppet/resource_api'

Puppet::ResourceApi.register_type(
  name: 'nexus_task',
  docs: <<~EOS,
    @summary Manage a scheduled task of nexus repository manager.

    Requires a Nexus version whose rest api can create tasks (POST v1/tasks); the task types and
    the properties each one takes are listed by the v1/tasks/templates endpoint. Nexus refuses a
    missing required property and an unknown one.

    Tasks run either manually or on a cron schedule (Quartz syntax, seconds first, in the time
    zone of the Nexus server): a cron expression covers the daily, weekly and monthly schedules.

    @example Compact a blob store every night
      nexus_task { 'Compact docker-proxy':
        type            => 'blobstore.compact',
        frequency       => 'cron',
        cron_expression => '0 0 2 * * ?',
        properties      => { 'blobstoreName' => 'docker-proxy' },
      }

    @example Remove a task by its name
      nexus_task { 'Compact docker-proxy':
        ensure => absent,
      }

    @example Delete unused Docker manifests and images
      nexus_task { 'Docker - delete unused manifests and images':
        type            => 'repository.docker.gc',
        frequency       => 'cron',
        cron_expression => '0 30 1 * * ?',
        properties      => { 'repositoryName' => '*', 'deployOffset' => 24 },
      }
  EOS
  features: ['canonicalize', 'custom_insync', 'simple_get_filter'],
  attributes: {
    ensure: {
      type: 'Enum[present, absent]',
      desc: 'Whether this task should be present or absent.',
      default: 'present'
    },
    name: {
      type: 'String[1]',
      desc: 'The name of the task (unique).',
      behaviour: :namevar
    },
    type: {
      type: 'Optional[String[1]]',
      desc: 'The task type, like blobstore.compact or repository.docker.gc. Required for a present task; a task is removed by its name alone.',
      behaviour: :init_only
    },
    enabled: {
      type: 'Boolean',
      desc: 'Whether the task runs on its schedule.',
      default: true
    },
    alert_email: {
      type: 'Optional[String[1]]',
      desc: 'Email address notified according to notification_condition.'
    },
    notification_condition: {
      type: "Enum['FAILURE', 'SUCCESS_FAILURE']",
      desc: 'When alert_email is notified: on failure only, or on success and failure.',
      default: 'FAILURE'
    },
    frequency: {
      type: 'Enum[manual, cron, once, hourly, daily, weekly, monthly]',
      desc: 'Run the task only when started by hand, or on cron_expression. Only manual and cron can be set;
             the other values are how Nexus reports a task scheduled otherwise, which Puppet then changes.',
      default: 'manual'
    },
    cron_expression: {
      type: 'Optional[String[1]]',
      desc: 'The schedule when frequency is cron, like 0 0 2 * * ? for every day at 02:00.'
    },
    properties: {
      type: 'Hash[String[1], Variant[String, Integer, Boolean]]',
      desc: 'The task settings, as the task template names them. Nexus stores them as strings.',
      default: {}
    }
  },
)

# Nexus refuses a task naming a repository that does not exist yet: a task is applied after the
# nexus_repository and the nexus_blobstore its properties name (repositoryName, blobstoreName).
Puppet::Type.type(:nexus_task).instance_eval do
  {
    nexus_repository: 'repositoryName',
    nexus_blobstore: 'blobstoreName',
  }.each do |type, key|
    autorequire(type) do
      properties = self[:properties]
      next [] if self[:ensure].to_s == 'absent' || !properties.is_a?(Hash)

      [properties[key]].compact
    end
  end
end
