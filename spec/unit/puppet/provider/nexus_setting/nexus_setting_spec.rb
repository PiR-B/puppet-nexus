# frozen_string_literal: true

require 'spec_helper'

ensure_module_defined('Puppet::Provider::NexusSetting')
require 'puppet/provider/nexus_setting/nexus_setting'

RSpec.describe Puppet::Provider::NexusSetting::NexusSetting do
  include ProviderHelpers

  subject(:provider) { described_class.new }

  it 'reads a setting from its endpoint' do
    allow(transport).to receive(:get_request).with(context, 'email').and_return(response({ 'enabled' => true, 'password' => nil }))
    expect(provider.get(context, ['email'])).to eq([{ ensure: 'present', name: 'email', attributes: { 'enabled' => true, 'password' => nil } }])
  end

  it 'fails when the rest api fails' do
    allow(transport).to receive(:get_request).with(context, 'email').and_return(response('boom', success: false))
    expect { provider.get(context, ['email']) }.to raise_error(Puppet::ResourceError, 'boom')
  end

  it 'sends the secrets with the attributes' do
    expect(transport).to receive(:put_request).with(context, 'email', { 'enabled' => true, 'password' => 'secret' }).and_return(response({}))
    provider.update(context, 'email', { attributes: { 'enabled' => true }, secrets: Puppet::Pops::Types::PSensitiveType::Sensitive.new({ 'password' => 'secret' }) })
  end

  it 'merges nested secrets into the nested attributes' do
    expect(transport).to receive(:put_request).with(
      context, 'http', { 'timeout' => 20, 'httpsProxy' => { 'host' => 'proxy.example.com', 'authInfo' => { 'username' => 'nexus', 'password' => 'secret' } } }
    ).and_return(response({}))
    provider.update(context, 'http', {
                      attributes: { 'timeout' => 20, 'httpsProxy' => { 'host' => 'proxy.example.com', 'authInfo' => { 'username' => 'nexus', 'password' => '****' } } },
                      secrets: Puppet::Pops::Types::PSensitiveType::Sensitive.new({ 'httpsProxy' => { 'authInfo' => { 'password' => 'secret' } } }),
                    })
  end

  it 'compares the unordered lists in any order, the others in order' do
    is = { attributes: { 'nonProxyHosts' => ['b', 'a'], 'order' => ['x', 'y'] } }
    should = { attributes: { 'nonProxyHosts' => ['a', 'b'], 'order' => ['x', 'y'] }, unordered: ['nonProxyHosts'] }
    expect(provider.insync?(context, 'http', :attributes, is, should)).to be(true)
    expect(provider.insync?(context, 'http', :attributes, is, should.merge(attributes: { 'nonProxyHosts' => ['a'], 'order' => ['x', 'y'] }))).to be(false)
    expect(provider.insync?(context, 'http', :attributes, is, should.merge(attributes: { 'nonProxyHosts' => ['a', 'b'], 'order' => ['y', 'x'] }))).to be(false)
    expect(provider.insync?(context, 'http', :attributes, is, { attributes: is[:attributes] })).to be(true)
    expect(provider.insync?(context, 'http', :attributes, is, { attributes: { 'nonProxyHosts' => ['a', 'b'], 'order' => ['x', 'y'] } })).to be(false)
  end

  it 'reads an empty string as null, at any depth' do
    is = { attributes: { 'username' => '', 'port' => 25, 'httpProxy' => { 'host' => '' } } }
    should = { attributes: { 'username' => nil, 'port' => 25, 'httpProxy' => { 'host' => nil } } }
    expect(provider.insync?(context, 'email', :attributes, is, should)).to be(true)
    expect(provider.insync?(context, 'email', :attributes, should, is)).to be(true)
    expect(provider.insync?(context, 'email', :attributes, is, { attributes: { 'username' => 'nexus', 'port' => 25, 'httpProxy' => { 'host' => nil } } })).to be(false)
    expect(provider.insync?(context, 'email', :attributes, is, { attributes: { 'username' => nil, 'port' => 26, 'httpProxy' => { 'host' => nil } } })).to be(false)
  end

  it 'sends the attributes alone without secrets' do
    expect(transport).to receive(:put_request).with(context, 'security/anonymous', { 'enabled' => false }).and_return(response({}))
    provider.update(context, 'security/anonymous', { attributes: { 'enabled' => false } })
  end

  it 'compares the secrets, which Nexus does not return, with the ones last sent' do
    expect(provider.insync?(context, 'email', :secrets, {}, {})).to be(true)
    expect(provider.insync?(context, 'email', :attributes, {}, {})).to be_nil
    secrets = Puppet::Pops::Types::PSensitiveType::Sensitive.new({ 'password' => 'secret' })
    expect(provider.insync?(context, 'email', :secrets, {}, { secrets: secrets })).to eq([false, PuppetX::Nexus::SentSecrets::UNRECORDED])
    allow(transport).to receive(:put_request).and_return(response({}))
    provider.update(context, 'email', { attributes: { 'enabled' => true }, secrets: secrets })
    expect(provider.insync?(context, 'email', :secrets, {}, { secrets: secrets })).to be(true)
    rotated = Puppet::Pops::Types::PSensitiveType::Sensitive.new({ 'password' => 'rotated' })
    expect(provider.insync?(context, 'email', :secrets, {}, { secrets: rotated })).to eq([false, PuppetX::Nexus::SentSecrets::CHANGED])
  end
end
