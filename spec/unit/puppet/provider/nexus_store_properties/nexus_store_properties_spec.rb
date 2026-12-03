# frozen_string_literal: true

require 'spec_helper'
require 'tmpdir'

ensure_module_defined('Puppet::Provider::NexusStoreProperties')
require 'puppet/provider/nexus_store_properties/nexus_store_properties'

RSpec.describe Puppet::Provider::NexusStoreProperties::NexusStoreProperties do
  subject(:provider) { described_class.new }

  let(:context) { double('context', debug: nil) } # rubocop:disable RSpec/VerifiedDoubles
  let(:dir) { Dir.mktmpdir }
  let(:path) { File.join(dir, 'nexus-store.properties') }
  let(:sensitive) { ->(value) { Puppet::Pops::Types::PSensitiveType::Sensitive.new(value) } }
  let(:properties) { { 'name' => 'nexus', 'type' => 'jdbc', 'jdbcUrl' => 'jdbc:postgresql://db.example.com:5432/nexus', 'username' => 'nexus' } }
  let(:wanted) { { name: path, ensure: 'present', properties: properties, password: sensitive.call('Secr3t-pw') } }

  after(:each) { FileUtils.rm_rf(dir) }

  # As Nexus writes the file back at start: a time stamp, its order, its escaping, mode 0664
  def written_by_nexus(password = 'Secr3t-pw')
    File.write(path, "#2026-12-03 21:19:54,304+0000\n#Thu Dec 03 21:19:54 UTC 2026\njdbcUrl=jdbc\\:postgresql\\://db.example.com\\:5432/nexus\n" \
                     "name=nexus\npassword=#{password}\ntype=jdbc\nusername=nexus\nmaximumPoolSize=50\n")
  end

  def insync(property, is, want = wanted)
    provider.insync?(context, path, property, is, provider.canonicalize(context, [want.dup]).first)
  end

  it 'reads nothing for a file that does not exist' do
    expect(provider.get(context, [path])).to eq([])
  end

  it 'is in sync with the file Nexus writes back, by value, the password read as Sensitive' do
    written_by_nexus
    is = provider.get(context, [path]).first
    expect(is[:password]).to be_a(Puppet::Pops::Types::PSensitiveType::Sensitive)
    expect(is.inspect).not_to include('Secr3t-pw')
    expect(insync(:properties, is)).to be(true)
    expect(insync(:password, is)).to be(true)
  end

  it 'takes the jdbc url escaped as in the file, as the earlier versions of the class nexus documented it' do
    written_by_nexus
    is = provider.get(context, [path]).first
    expect(insync(:properties, is, wanted.merge(properties: properties.merge('jdbcUrl' => 'jdbc\\:postgresql\\://db.example.com\\:5432/nexus')))).to be(true)
  end

  it 'reports a changed property by name and a changed password without its value' do
    written_by_nexus('old-password')
    is = provider.get(context, [path]).first
    expect(insync(:properties, is, wanted.merge(properties: properties.merge('username' => 'other')))).to eq([false, 'changed: username'])
    expect(insync(:password, is)).to eq([false, 'password changed'])
  end

  it 'sets the values given and keeps the others, in place, so that the owner and the mode stay' do
    written_by_nexus('old-password')
    File.chmod(0o640, path)
    provider.update(context, path, provider.canonicalize(context, [wanted.dup]).first)
    expect(PuppetX::Nexus::Properties.parse(File.read(path))).to eq(properties.merge('password' => 'Secr3t-pw', 'maximumPoolSize' => '50'))
    expect(File.stat(path).mode & 0o777).to eq(0o640)
    expect(File.read(path)).to include('jdbcUrl=jdbc\\:postgresql\\://db.example.com\\:5432/nexus')
  end

  it 'creates the file readable by its owner only' do
    provider.create(context, path, wanted)
    expect(File.stat(path).mode & 0o777).to eq(0o600)
    is = provider.get(context, [path]).first
    expect(insync(:properties, is)).to be(true)
    expect(insync(:password, is)).to be(true)
  end

  it 'leaves the password unmanaged when none is given' do
    written_by_nexus
    is = provider.get(context, [path]).first
    expect(insync(:password, is, wanted.merge(password: nil))).to be(true)
  end

  it 'never shows the password, also when the manifest does not give it as Sensitive' do
    resource = Puppet::Resource.new('Nexus_store_properties', path, parameters: { properties: properties, password: 'plain' })
    instance = Puppet::Type.type(:nexus_store_properties).new(resource)
    expect(instance.parameter(:password).sensitive).to be(true)
  end
end
