# frozen_string_literal: true

require 'puppet/resource_api/simple_provider'
require_relative '../../../puppet_x/nexus/device'
require_relative '../../../puppet_x/nexus/insync'

# Implementation for the nexus_task type using the Resource API.
class Puppet::Provider::NexusTask::NexusTask < Puppet::ResourceApi::SimpleProvider
  # Attributes that may be left out of the manifest (Puppet loads a provider file more than once:
  # the constant is assigned once)
  OPTIONAL = [:alert_email, :cron_expression].freeze unless const_defined?(:OPTIONAL, false)

  # The connection to the rest api is set up at the first read or change
  prepend PuppetX::Nexus::Device

  # Return the requested tasks as resources
  def get(context, names = nil)
    tasks(context).map { |task|
      next unless names.nil? || names.empty? || names.include?(task['name'])

      cron = task['schedule'] == 'advanced'
      {
        name: task['name'],
        ensure: 'present',
        type: task['type'],
        enabled: task['enabled'],
        alert_email: blank_to_nil(task['alertEmail']),
        notification_condition: task['notificationCondition'],
        # The rest api takes a cron schedule and returns it as 'advanced'. Other schedules
        # (daily, weekly...) are returned as they are, so a manifest can take such a task over.
        frequency: cron ? 'cron' : task['schedule'],
        cron_expression: cron ? task['cronExpression'] : nil,
        properties: task['properties'] || {},
      }
    }.compact
  end

  # Nexus stores every property as a string. A present task needs its type, which a task being
  # removed may leave out.
  def canonicalize(_context, resources)
    resources.each do |resource|
      raise Puppet::ResourceError, "nexus_task[#{resource[:name]}]: type is required for a present task" if resource[:ensure].to_s == 'present' && resource[:type].nil?
      next unless resource[:properties].is_a?(Hash)

      resource[:properties] = resource[:properties].each_with_object({}) do |(key, value), properties|
        properties[key.to_s] = value.to_s
      end
    end
  end

  # A removed attribute is reported on ensure (see PuppetX::Nexus::Insync); every other property
  # gets the default comparison (nil).
  def insync?(_context, _name, property_name, is_hash, should_hash)
    PuppetX::Nexus::Insync.removed(property_name, is_hash, should_hash, OPTIONAL, [:type, :enabled, :alert_email, :notification_condition, :frequency, :cron_expression, :properties])
  end

  def create(context, name, should)
    validate(should)

    res = context.transport.post_request(context, 'tasks', body(name, should))

    raise Puppet::ResourceError, res.body unless res.success?
  end

  # The type of a task cannot change: the rest api refuses it in an update. The rest api merges
  # the properties with the stored ones: a property no longer in the manifest is sent as null,
  # which removes it.
  def update(context, name, should)
    validate(should)

    task = tasks(context).find { |t| t['name'] == name }
    raise Puppet::ResourceError, "task #{name} not found" if task.nil?

    body = body(name, should).reject { |key, _| key == 'type' }
    (task['properties'] || {}).each_key { |key| body['properties'][key] = nil unless body['properties'].key?(key) }
    res = context.transport.put_request(context, "tasks/#{task['id']}", body)

    raise Puppet::ResourceError, res.body unless res.success?
  end

  def delete(context, name)
    id = task_id(context, name)
    return if id.nil?

    res = context.transport.delete_request(context, "tasks/#{id}")

    raise Puppet::ResourceError, res.body unless res.success?
  end

  private

  def validate(should)
    raise Puppet::ResourceError, 'type is required for a present task' if should[:type].nil?
    raise Puppet::ResourceError, "frequency #{should[:frequency]} cannot be set, use cron" unless ['manual', 'cron'].include?(should[:frequency])
    raise Puppet::ResourceError, 'cron_expression is required with frequency cron' if should[:frequency] == 'cron' && should[:cron_expression].nil?
    raise Puppet::ResourceError, 'cron_expression is only used with frequency cron' if should[:frequency] == 'manual' && !should[:cron_expression].nil?
  end

  def blank_to_nil(value)
    (value == '') ? nil : value
  end

  def tasks(context)
    res = context.transport.get_request(context, 'tasks')

    raise Puppet::ResourceError, res.body unless res.success?

    Puppet::Util::Json.load(res.body)['items'] || []
  end

  def task_id(context, name)
    task = tasks(context).find { |t| t['name'] == name }
    task && task['id']
  end

  def body(name, should)
    frequency = { 'schedule' => should[:frequency] }
    frequency['cronExpression'] = should[:cron_expression] if should[:frequency] == 'cron'

    {
      'type' => should[:type],
      'name' => name,
      'enabled' => should[:enabled],
      'alertEmail' => should[:alert_email],
      'notificationCondition' => should[:notification_condition],
      'frequency' => frequency,
      'properties' => (should[:properties] || {}).dup,
    }
  end
end
