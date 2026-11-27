# frozen_string_literal: true

require 'spec_helper'

describe 'nexus::config::ssrf_protection' do
  it 'keeps the protection on and allows nothing by default' do
    is_expected.to contain_nexus_setting('security/ssrf-protection').with(
      attributes: { 'enabled' => true, 'allowedIPs' => [], 'allowedDomains' => [] },
    )
  end

  it 'compares the lists in any order, as Nexus returns them in its own' do
    is_expected.to contain_nexus_setting('security/ssrf-protection').with(unordered: ['allowedIPs', 'allowedDomains'])
  end

  context 'with allowed addresses and host names' do
    let(:params) { { allowed_ips: ['192.0.2.10', '2001:db8::10'], allowed_domains: ['smtp.example.com'] } }

    it 'sends them' do
      is_expected.to contain_nexus_setting('security/ssrf-protection').with(
        attributes: { 'enabled' => true, 'allowedIPs' => ['192.0.2.10', '2001:db8::10'], 'allowedDomains' => ['smtp.example.com'] },
      )
    end
  end

  context 'with a range, which Nexus stores but does not apply' do
    let(:params) { { allowed_ips: ['192.0.2.0/24'] } }

    it { is_expected.to compile.and_raise_error(%r{allowed_ips}) }
  end
end
