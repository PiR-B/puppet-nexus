# frozen_string_literal: true

require 'puppet/resource_api/simple_provider'
require_relative '../../../puppet_x/nexus/properties'

# Implementation for the nexus_store_properties type using the Resource API: a local file, compared by
# its values, as Nexus writes it again at every start.
class Puppet::Provider::NexusStoreProperties::NexusStoreProperties < Puppet::ResourceApi::SimpleProvider
  # Puppet loads a provider file more than once: each constant is assigned once
  PASSWORD = 'password' unless const_defined?(:PASSWORD, false)
  COMMENT = 'Written by Puppet (nexus_store_properties); Nexus writes this file again at start' unless const_defined?(:COMMENT, false)

  # The files asked for that exist, their password Sensitive
  def get(_context, names = nil)
    Array(names).filter_map do |path|
      next unless File.file?(path)

      properties = PuppetX::Nexus::Properties.parse(File.read(path))
      password = properties.delete(PASSWORD)
      resource = { name: path, ensure: 'present', properties: properties }
      resource[:password] = Puppet::Pops::Types::PSensitiveType::Sensitive.new(password) unless password.nil?
      resource
    end
  end

  # A value given escaped as in the file is compared plain
  def canonicalize(_context, resources)
    resources.each do |resource|
      next unless resource[:properties].is_a?(Hash)

      resource[:properties] = resource[:properties].to_h { |key, value| [key, PuppetX::Nexus::Properties.plain(value)] }
    end
  end

  # The properties given are compared, the others the file holds are not; the password by value, the
  # change reported without it. Every other property gets the default comparison (nil).
  def insync?(_context, _name, property_name, is_hash, should_hash)
    case property_name
    when :properties
      current = is_hash[:properties] || {}
      changed = (should_hash[:properties] || {}).reject { |key, value| current[key] == value }.keys.sort
      changed.empty? || [false, "changed: #{changed.join(', ')}"]
    when :password
      return true if should_hash[:password].nil?

      unwrap(is_hash[:password]) == unwrap(should_hash[:password]) || [false, 'password changed']
    end
  end

  def create(_context, name, should)
    write(name, {}, should)
  end

  # The properties the file holds and the manifest does not give are kept
  def update(_context, name, should)
    write(name, PuppetX::Nexus::Properties.parse(File.read(name)), should)
  end

  def delete(_context, name)
    File.delete(name)
  end

  private

  def unwrap(value)
    value.respond_to?(:unwrap) ? value.unwrap : value
  end

  # Written in place, so that the owner and the mode stay; a new file is readable by its owner only
  def write(path, current, should)
    properties = current.merge(should[:properties] || {})
    properties[PASSWORD] = unwrap(should[:password]) unless should[:password].nil?
    File.open(path, File::WRONLY | File::CREAT | File::TRUNC, 0o600) do |file|
      file.write(PuppetX::Nexus::Properties.dump(properties, COMMENT))
    end
  end
end
