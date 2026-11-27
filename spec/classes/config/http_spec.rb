# frozen_string_literal: true

require 'spec_helper'

describe 'nexus::config::http' do
  let(:setting) { catalogue.resource('Nexus_setting', 'http') }
  let(:no_auth) { { 'enabled' => false, 'username' => '', 'password' => '', 'ntlmHost' => '', 'ntlmDomain' => '' } }

  it 'sends every field, without a proxy by default' do
    expect(setting[:attributes]).to eq(
      'nonProxyHosts' => [], 'userAgent' => '', 'timeout' => 20, 'retries' => 2,
      'httpProxy' => { 'enabled' => false, 'host' => '', 'port' => '', 'authInfo' => no_auth },
      'httpsProxy' => { 'enabled' => false, 'host' => '', 'port' => '', 'authInfo' => no_auth }
    )
    expect(setting[:secrets]).to be_nil
    expect(setting[:unordered]).to eq(['nonProxyHosts'])
  end

  context 'with proxies, one with a login' do
    let(:params) do
      {
        http_proxy: { 'host' => 'proxy.example.com', 'port' => 3128 },
        https_proxy: { 'host' => 'proxy.example.com', 'port' => 3129, 'username' => 'nexus', 'password' => sensitive('secret') },
        non_proxy_hosts: ['*.example.com'],
      }
    end

    it 'sends the port as a string and the password masked, as Nexus returns them' do
      expect(setting[:attributes]['httpProxy']).to eq('enabled' => true, 'host' => 'proxy.example.com', 'port' => '3128', 'authInfo' => no_auth)
      expect(setting[:attributes]['httpsProxy']).to eq(
        'enabled' => true, 'host' => 'proxy.example.com', 'port' => '3129',
        'authInfo' => { 'enabled' => true, 'username' => 'nexus', 'password' => '****', 'ntlmHost' => '', 'ntlmDomain' => '' }
      )
      expect(setting[:attributes]['nonProxyHosts']).to eq(['*.example.com'])
    end

    it 'sends the password itself as a secret' do
      expect(setting[:secrets]).to eq('httpsProxy' => { 'authInfo' => { 'password' => 'secret' } })
      expect(setting.sensitive_parameters).to include(:secrets)
    end
  end

  context 'with a proxy given as a whole Sensitive' do
    let(:params) { { https_proxy: sensitive({ 'host' => 'proxy.example.com', 'port' => 3128, 'username' => 'nexus', 'password' => 'secret' }) } }

    it 'reads it the same' do
      expect(setting[:attributes]['httpsProxy']).to include('enabled' => true, 'host' => 'proxy.example.com', 'port' => '3128')
      expect(setting[:secrets]).to eq('httpsProxy' => { 'authInfo' => { 'password' => 'secret' } })
      expect(setting.sensitive_parameters).to include(:secrets)
    end
  end

  context 'with a proxy given as a url' do
    let(:params) { { http_proxy: { 'host' => 'http://proxy.example.com', 'port' => 3128 } } }

    it { is_expected.to compile.and_raise_error(%r{http_proxy}) }
  end
end
