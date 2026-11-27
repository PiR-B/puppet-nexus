# frozen_string_literal: true

# Define the module a Resource API provider is nested in, so the provider can be loaded on its own.
def ensure_module_defined(module_name)
  module_name.split('::').reduce(Object) do |parent, name|
    parent.const_set(name, Module.new) unless parent.const_defined?(name, false)
    parent.const_get(name, false)
  end
end

Dir[File.join(__dir__, 'support', '*.rb')].sort.each { |file| require file }
