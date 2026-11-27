# frozen_string_literal: true

# The namespace of the helpers of Puppet modules
module PuppetX; end

# The helpers of this module
module PuppetX::Nexus; end

# Redaction of the attributes that hold a secret
module PuppetX::Nexus::Sensitive
  # Puppet redacts a value in its logs, its debug output and its reports only when the manifest gives
  # it as Sensitive. Treat the given attributes of the type as if it did, whatever the manifest gives:
  # the Resource API then wraps their values in Sensitive and Puppet marks them sensitive.
  def self.always(type, *attributes)
    type.prepend(Module.new do
      define_method(:initialize) do |resource|
        if resource.is_a?(Puppet::Resource)
          given = attributes.reject { |attribute| resource[attribute].nil? }
          resource.sensitive_parameters = (resource.sensitive_parameters || []) | given
        elsif resource.is_a?(Hash)
          resource = resource.to_h do |key, value|
            wrap = attributes.include?(key.to_sym) && !value.nil? && !value.is_a?(Puppet::Pops::Types::PSensitiveType::Sensitive)
            [key, wrap ? Puppet::Pops::Types::PSensitiveType::Sensitive.new(value) : value]
          end
        end
        super(resource)
      end
    end)
  end
end
