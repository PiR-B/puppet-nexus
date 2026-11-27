# frozen_string_literal: true

# The namespace of the helpers of Puppet modules
module PuppetX; end

# The helpers of this module
module PuppetX::Nexus; end

# Comparisons shared by the providers
module PuppetX::Nexus::Insync
  # An attribute left out of the manifest is not a property Puppet compares, so one removed from
  # the manifest would stay in Nexus. On the ensure property of a resource present on both sides,
  # report the resource out of sync instead, naming the attributes no longer set and the other
  # compared attributes that change (Puppet then reports this message alone). Returns nil, the
  # default comparison, otherwise.
  def self.removed(property_name, is_hash, should_hash, optional, compared)
    return nil unless property_name == :ensure && is_hash[:ensure].to_s == 'present' && should_hash[:ensure].to_s == 'present'

    removed = optional.select { |attribute| !should_hash.key?(attribute) && !is_hash[attribute].nil? }
    return nil if removed.empty?

    changed = compared.select { |attribute| should_hash.key?(attribute) && should_hash[attribute] != is_hash[attribute] }
    message = "no longer set: #{removed.join(', ')}"
    message += "; also changed: #{changed.join(', ')}" unless changed.empty?
    [false, message]
  end
end
