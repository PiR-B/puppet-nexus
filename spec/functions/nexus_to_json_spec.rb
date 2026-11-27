# frozen_string_literal: true

require 'spec_helper'
require 'json'

describe 'nexus::to_json' do
  it { is_expected.to run.with_params({ 'a' => 1 }).and_return("{\n  \"a\": 1\n}\n") }

  it 'writes any password so that it reads back the same' do
    data = { 'password' => 'q"b\\s ${x} // # é' }
    expect(JSON.parse(call_function('nexus::to_json', data))).to eq(data)
  end
end
