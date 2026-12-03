# frozen_string_literal: true

require 'spec_helper'

ensure_module_defined('Puppet::Provider::NexusRepository')
require 'puppet/provider/nexus_repository/nexus_repository'

RSpec.describe Puppet::Provider::NexusRepository::NexusRepository do
  include ProviderHelpers

  subject(:provider) { described_class.new }

  let(:is) do
    {
      ensure: 'present',
      attributes: {
        'online' => true,
        'storage' => { 'blobStoreName' => 'npm', 'strictContentTypeValidation' => true, 'writePolicy' => 'ALLOW' },
        'proxy' => { 'remoteUrl' => 'https://registry.npmjs.org', 'preserveEncodedCharacters' => false },
        'cleanup' => { 'policyNames' => ['unused'] },
        'group' => { 'memberNames' => ['a', 'b'] },
      },
    }
  end

  def insync(attributes)
    provider.insync?(context, 'npm', :attributes, is, { ensure: 'present', attributes: attributes })
  end

  it 'leaves properties other than the attributes to the default comparison' do
    expect(provider.insync?(context, 'npm', :ensure, is, { ensure: 'present' })).to be_nil
  end

  it 'is in sync when the manifest sets a part of what Nexus returns' do
    expect(insync('online' => true, 'storage' => { 'blobStoreName' => 'npm' })).to be(true)
  end

  it 'ignores the fields Nexus does not return' do
    expect(insync('online' => true, 'npm' => { 'removeQuarantined' => false }, 'routingRuleName' => nil)).to be(true)
  end

  it 'reports an undef value where Nexus has one, so a removed setting is cleared' do
    expect(insync('proxy' => { 'preserveEncodedCharacters' => nil })).to be(false)
  end

  it 'reports a different value' do
    expect(insync('storage' => { 'writePolicy' => 'DENY' })).to be(false)
  end

  it 'compares lists whole' do
    expect(insync('cleanup' => { 'policyNames' => [] })).to be(false)
    expect(insync('cleanup' => { 'policyNames' => ['unused'] })).to be(true)
    expect(insync('group' => { 'memberNames' => ['b', 'a'] })).to be(false)
  end

  it 'compares the cleanup policies in any order, which Nexus returns in its own' do
    is[:attributes]['cleanup'] = { 'policyNames' => ['b-policy', 'c-policy', 'a-policy'] }
    expect(insync('cleanup' => { 'policyNames' => ['c-policy', 'a-policy', 'b-policy'] })).to be(true)
    expect(insync('cleanup' => { 'policyNames' => ['c-policy', 'a-policy'] })).to be(false)
  end

  it 'compares the secrets, which Nexus does not return, with the ones last sent: a rotated remote password alone is sent' do
    secrets = Puppet::Pops::Types::PSensitiveType::Sensitive.new({ 'httpClient' => { 'authentication' => { 'password' => 'secret' } } })
    rotated = Puppet::Pops::Types::PSensitiveType::Sensitive.new({ 'httpClient' => { 'authentication' => { 'password' => 'rotated' } } })
    expect(provider.insync?(context, 'npm', :secrets, is, { secrets: secrets })).to eq([false, PuppetX::Nexus::SentSecrets::UNRECORDED])
    allow(transport).to receive(:put_request).and_return(response({}))
    allow(transport).to receive(:post_request).and_return(response({}))
    provider.update(context, 'npm', { format: 'npm', type: 'proxy', attributes: { 'online' => true }, secrets: secrets })
    expect(provider.insync?(context, 'npm', :secrets, is, { secrets: secrets })).to be(true)
    expect(provider.insync?(context, 'npm', :secrets, is, { secrets: rotated })).to eq([false, PuppetX::Nexus::SentSecrets::CHANGED])
    expect(transport).to receive(:put_request).with(context, 'repositories/npm/proxy/npm', hash_including('httpClient' => { 'authentication' => { 'password' => 'rotated' } }))
                                              .and_return(response({}))
    provider.update(context, 'npm', { format: 'npm', type: 'proxy', attributes: { 'online' => true }, secrets: rotated })
    expect(provider.insync?(context, 'npm', :secrets, is, { secrets: rotated })).to be(true)
  end

  it 'sends the secrets merged into the attributes' do
    expect(transport).to receive(:post_request).with(
      context, 'repositories/raw/proxy',
      { 'httpClient' => { 'authentication' => { 'type' => 'username', 'username' => 'reader', 'password' => 'secret' } }, :name => 'files' }
    ).and_return(response({}))
    provider.create(context, 'files', {
                      format: 'raw', type: 'proxy',
                      attributes: { 'httpClient' => { 'authentication' => { 'type' => 'username', 'username' => 'reader', 'password' => nil } } },
                      secrets: Puppet::Pops::Types::PSensitiveType::Sensitive.new({ 'httpClient' => { 'authentication' => { 'password' => 'secret' } } }),
                    })
  end

  it 'reports a hash where Nexus returns a scalar' do
    expect(insync('online' => { 'value' => true })).to be(false)
  end

  context 'with the signing key of an alpine, an apt or a terraform repository' do
    def sensitive(value)
      Puppet::Pops::Types::PSensitiveType::Sensitive.new(value)
    end

    def read(format, type, name, body)
      allow(transport).to receive(:get_request).with(context, 'repositories').and_return(response([{ 'name' => name, 'format' => format, 'type' => type }]))
      allow(transport).to receive(:get_request).with(context, "repositories/#{format}/#{type}/#{name}").and_return(response(body))
      provider.get(context, [name]).first
    end

    # The secrets as last sent are the ones of the manifest: only the key Nexus holds is compared here
    before(:each) { allow(PuppetX::Nexus::SentSecrets).to receive(:insync?).and_return(true) }

    def signing_insync(is_secrets, should_secrets, format: 'alpine')
      result = provider.insync?(context, 'apk', :secrets, { ensure: 'present', format: format, secrets: is_secrets }, { ensure: 'present', format: format, secrets: should_secrets })
      expect(result).to eq([false, 'the signing key differs from the one Nexus holds']) if result.is_a?(Array)
      result.is_a?(Array) ? result.first : result
    end

    it 'keeps the private key Nexus returns out of the attributes, as a secret' do
      resource = read('alpine', 'proxy', 'apk', 'name' => 'apk', 'format' => 'alpine', 'type' => 'proxy', 'url' => 'u', 'online' => true,
                                                'alpineSigning' => { 'keypair' => 'rsa-key', 'passphrase' => nil })
      expect(resource[:attributes]).to eq('online' => true)
      expect(resource[:secrets]).to be_a(Puppet::Pops::Types::PSensitiveType::Sensitive)
      expect(resource[:secrets].unwrap).to eq('alpineSigning' => { 'keypair' => 'rsa-key' })
      expect(resource.inspect).not_to include('rsa-key')
    end

    it 'reads a repository without a key, and no secret for the repositories without signing' do
      expect(read('terraform', 'hosted', 'tf', 'online' => true, 'terraformSigning' => nil)[:secrets].unwrap).to eq('terraformSigning' => { 'keypair' => nil })
      expect(read('terraform', 'proxy', 'tf-proxy', 'online' => true, 'terraform' => { 'requireAuthentication' => false })).not_to have_key(:secrets)
      expect(read('raw', 'proxy', 'files', 'online' => true)).not_to have_key(:secrets)
    end

    it 'compares the key, not the passphrase Nexus does not return' do
      held = sensitive('alpineSigning' => { 'keypair' => 'rsa-key' })
      expect(signing_insync(held, sensitive('alpineSigning' => { 'keypair' => 'rsa-key', 'passphrase' => 'phrase' }))).to be(true)
      expect(signing_insync(held, sensitive('alpineSigning' => { 'keypair' => 'new-key', 'passphrase' => nil }))).to be(false)
    end

    it 'reports a key the manifest removes or adds' do
      expect(signing_insync(sensitive('alpineSigning' => { 'keypair' => 'rsa-key' }), sensitive('alpineSigning' => nil))).to be(false)
      expect(signing_insync(sensitive('alpineSigning' => { 'keypair' => nil }), sensitive('alpineSigning' => { 'keypair' => 'rsa-key' }))).to be(false)
      expect(signing_insync(sensitive('alpineSigning' => { 'keypair' => nil }), sensitive('alpineSigning' => nil))).to be(true)
    end

    it 'compares the terraform key under its own name' do
      held = sensitive('terraformSigning' => { 'keypair' => 'pgp-key' })
      expect(signing_insync(held, sensitive('terraformSigning' => { 'keypair' => 'pgp-key' }), format: 'terraform')).to be(true)
      expect(signing_insync(held, sensitive('terraformSigning' => { 'keypair' => 'other' }), format: 'terraform')).to be(false)
    end

    it 'keeps the private key of a hosted apt repository out of the attributes, and reads none on a proxy' do
      hosted = read('apt', 'hosted', 'debs', 'online' => true, 'apt' => { 'distribution' => 'trixie' },
                                             'aptSigning' => { 'keypair' => 'pgp-key', 'passphrase' => nil })
      expect(hosted[:attributes]).to eq('online' => true, 'apt' => { 'distribution' => 'trixie' })
      expect(hosted[:secrets].unwrap).to eq('aptSigning' => { 'keypair' => 'pgp-key' })
      expect(hosted.inspect).not_to include('pgp-key')
      proxy = read('apt', 'proxy', 'debian', 'online' => true, 'aptSigning' => nil)
      expect(proxy[:attributes]).to eq('online' => true)
      expect(proxy[:secrets].unwrap).to eq('aptSigning' => { 'keypair' => nil })
    end

    it 'compares the apt key under its own name, and a proxy without a key stays in sync' do
      held = sensitive('aptSigning' => { 'keypair' => 'pgp-key' })
      expect(signing_insync(held, sensitive('aptSigning' => { 'keypair' => 'pgp-key', 'passphrase' => 'phrase' }), format: 'apt')).to be(true)
      expect(signing_insync(held, sensitive('aptSigning' => { 'keypair' => 'other' }), format: 'apt')).to be(false)
      expect(signing_insync(sensitive('aptSigning' => { 'keypair' => nil }), nil, format: 'apt')).to be(true)
      expect(signing_insync(sensitive('aptSigning' => { 'keypair' => nil }), sensitive('httpClient' => { 'authentication' => { 'password' => 'p' } }), format: 'apt')).to be(true)
    end

    it 'reads no secret when Nexus returns no signing field at all, and then compares none' do
      ['alpine', 'apt', 'terraform'].each do |format|
        resource = read(format, 'hosted', "#{format}-repo", 'online' => true)
        expect(resource).not_to have_key(:secrets)
        should = { ensure: 'present', format: format, secrets: sensitive(described_class::SIGNING[format] => { 'keypair' => 'a-key' }) }
        expect(provider.insync?(context, resource[:name], :secrets, resource, should)).to be(true)
      end
    end

    it 'leaves the key unmanaged when the secrets have no signing block' do
      held = sensitive('alpineSigning' => { 'keypair' => 'rsa-key' })
      remote = { 'httpClient' => { 'authentication' => { 'password' => 'p' } } }
      expect(signing_insync(held, sensitive(remote))).to be(true)
      expect(signing_insync(held, remote)).to be(true)
      expect(signing_insync(held, sensitive({}))).to be(true)
      expect(signing_insync(held, sensitive(remote.merge('alpineSigning' => { 'keypair' => nil })))).to be(false)
      expect(signing_insync(held, sensitive(remote.merge('alpineSigning' => { 'keypair' => 'rsa-key' })))).to be(true)
    end

    it 'reads the key from secrets given as a plain hash too' do
      held = sensitive('alpineSigning' => { 'keypair' => 'rsa-key' })
      expect(signing_insync(held, { 'alpineSigning' => { 'keypair' => 'rsa-key', 'passphrase' => 'phrase' } })).to be(true)
      expect(signing_insync(held, { alpineSigning: { keypair: 'rsa-key' } })).to be(true)
      expect(signing_insync(held, { 'alpineSigning' => { 'keypair' => 'new-key' } })).to be(false)
      expect(signing_insync({ 'alpineSigning' => { 'keypair' => 'rsa-key' } }, sensitive('alpineSigning' => { 'keypair' => 'rsa-key' }))).to be(true)
    end

    it 'compares no key for the other formats' do
      expect(provider.insync?(context, 'files', :secrets, { ensure: 'present', format: 'raw' }, { secrets: sensitive('x' => 'y') })).to be(true)
    end

    it 'sends the key and the passphrase merged into the attributes' do
      expect(transport).to receive(:post_request).with(
        context, 'repositories/alpine/group',
        { 'online' => true, 'alpineSigning' => { 'keypair' => 'rsa-key', 'passphrase' => 'phrase' }, :name => 'apk' }
      ).and_return(response({}))
      provider.create(context, 'apk', {
                        format: 'alpine', type: 'group', attributes: { 'online' => true },
                        secrets: sensitive('alpineSigning' => { 'keypair' => 'rsa-key', 'passphrase' => 'phrase' }),
                      })
    end
  end

  describe 'the calls after an update' do
    let(:online) { { format: 'raw', attributes: { 'online' => true } } }

    def update(type, should = online, is: nil)
      allow(context).to receive(:type).and_return(double('type', feature?: true, ensurable?: true, namevars: [:name])) # rubocop:disable RSpec/VerifiedDoubles
      allow(context).to receive(:updating).and_yield
      if is
        provider.set(context, 'r' => { is: is.merge(name: 'r', ensure: 'present'), should: should.merge(name: 'r', ensure: 'present', type: type) })
      else
        provider.update(context, 'r', should.merge(type: type))
      end
    end

    before(:each) { allow(transport).to receive(:put_request).and_return(response({})) }

    it 'are not made when Nexus refuses the update, which fails' do
      allow(transport).to receive(:put_request).and_return(response({ 'error' => 'refused' }, success: false, code: 400))
      expect(transport).not_to receive(:post_request)
      expect { update('group') }.to raise_error(Puppet::ResourceError, %r{refused})
    end

    it 'forget the cache of a group and a proxy, rebuild the index of a hosted repository and a proxy' do
      expect(transport).to receive(:post_request).with(context, 'repositories/r/invalidate-cache', '').once.and_return(response({}))
      update('group')
      expect(transport).to receive(:post_request).with(context, 'repositories/r/rebuild-index', '').once.and_return(response({}))
      update('hosted')
      expect(transport).to receive(:post_request).with(context, 'repositories/r/invalidate-cache', '').once.ordered.and_return(response({}))
      expect(transport).to receive(:post_request).with(context, 'repositories/r/rebuild-index', '').once.ordered.and_return(response({}))
      update('proxy')
    end

    it 'rebuild no index when only the secrets are sent again, but forget the cache of a proxy' do
      secrets = online.merge(secrets: Puppet::Pops::Types::PSensitiveType::Sensitive.new({ 'httpClient' => { 'authentication' => { 'password' => 'rotated' } } }))
      expect(transport).to receive(:post_request).with(context, 'repositories/r/invalidate-cache', '').once.and_return(response({}))
      expect(transport).not_to receive(:post_request).with(context, 'repositories/r/rebuild-index', '')
      update('proxy', secrets, is: { attributes: { 'online' => true, 'storage' => { 'blobStoreName' => 'default' } } })
      update('hosted', secrets, is: { attributes: { 'online' => true } })
    end

    it 'rebuild the index when the attributes change' do
      expect(transport).to receive(:post_request).with(context, 'repositories/r/rebuild-index', '').and_return(response({}))
      update('hosted', online, is: { attributes: { 'online' => false } })
    end

    it 'report a refused one as a warning, the update itself made' do
      allow(transport).to receive(:post_request).and_return(response('task already running', success: false, code: 409))
      expect(context).to receive(:warning).with('r', 'rebuild-index refused by Nexus (409): task already running')
      expect { update('hosted') }.not_to raise_error
      expect(PuppetX::Nexus::SentSecrets.insync?('nexus_repository', 'r', nil)).to be(true)
    end
  end
end
