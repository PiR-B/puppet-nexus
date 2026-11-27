# frozen_string_literal: true

require 'spec_helper'

describe 'nexus::config::email' do
  context 'with defaults' do
    it { is_expected.to compile }

    attributes = {
      'enabled' => false,
      'host' => 'localhost',
      'port' => 25,
      'username' => nil,
      'password' => nil,
      'fromAddress' => 'nexus@example.org',
      'subjectPrefix' => nil,
      'startTlsEnabled' => false,
      'startTlsRequired' => false,
      'sslOnConnectEnabled' => false,
      'sslServerIdentityCheckEnabled' => false,
      'nexusTrustStoreEnabled' => false,
    }

    it {
      is_expected.to contain_nexus_setting('email').with('attributes' => attributes, 'secrets' => nil)
    }

    # with() also matches an empty string for nil: compare the values themselves
    it 'sends what is not set as null, as Nexus returns it, not as an empty string' do
      expect(catalogue.resource('Nexus_setting', 'email')[:attributes]).to eq(attributes)
    end
  end

  it 'sends the empty user name as null, as Nexus returns it' do
    expect(catalogue.resource('Nexus_setting', 'email')[:attributes]['username']).to be_nil
  end

  context 'with a password' do
    let(:params) { { enabled: true, host: 'smtp.example.com', username: 'nexus', password: sensitive('secret') } }
    let(:setting) { catalogue.resource('Nexus_setting', 'email') }

    it 'sends it as a secret, never compared nor shown, and compares the null Nexus returns' do
      expect(setting[:attributes]['password']).to be_nil
      expect(setting[:attributes]['username']).to eq('nexus')
      expect(setting[:secrets]).to eq('password' => 'secret')
      expect(setting.sensitive_parameters).to include(:secrets)
    end
  end
end
