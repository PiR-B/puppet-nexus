# frozen_string_literal: true

require 'puppet/util/network_device/config'
require_relative '../../puppet/transport/nexus_rest_api'

# The namespace of the helpers of Puppet modules
module PuppetX; end

# The helpers of this module
module PuppetX::Nexus; end

# The connection of the providers to the rest api, set up at their first read or change, not when
# Puppet builds the resources: on a new node, the device configuration that names the rest api is
# written by the same catalog (see nexus::config::device), after the resources are built.
module PuppetX::Nexus::Device
  # How long the first connection of a run waits for Nexus, which a change of its configuration
  # (properties, memory, secrets key) restarts in the same run
  WAIT = 300 unless const_defined?(:WAIT, false)
  # Seconds between two tries
  INTERVAL = 5 unless const_defined?(:INTERVAL, false)

  def get(context, *args)
    @nexus_device ||= PuppetX::Nexus::Device.ready
    super
  end

  def set(context, changes)
    @nexus_device ||= PuppetX::Nexus::Device.ready
    super
  end

  # The Resource API keeps one provider per device: a provider built once the device is current
  # (the second one of a type, built after the first one made it known) reuses it
  def self.ready
    Puppet::Util::NetworkDevice.current ? true : inject
  end

  # Make the device of the rest api known to the Resource API transport, which connects to it.
  # While Nexus does not answer (it starts), the first connection of the run tries again for up to
  # WAIT seconds; once that wait ran out, the connections of the next WAIT seconds do not wait.
  # Returns whether there was a device to make known.
  def self.inject
    local_device = Puppet::Util::NetworkDevice::Config.devices['localhost_nexus_rest_api']
    config_file = local_device['url'] unless local_device.nil?
    return false if config_file.nil?

    deadline = Time.now + ((@gave_up_until && Time.now < @gave_up_until) ? 0 : WAIT)
    begin
      Puppet::ResourceApi::Transport.inject_device('nexus_rest_api', config_file)
    rescue Puppet::Transport::NexusRestApi::AuthenticationError
      raise
    rescue StandardError => e
      if Time.now >= deadline
        @gave_up_until = Time.now + WAIT
        raise
      end

      Puppet.debug("Nexus does not answer yet: #{e.message}")
      pause(INTERVAL)
      retry
    end
    true
  end

  def self.pause(seconds)
    Kernel.sleep(seconds)
  end
end
