# frozen_string_literal: true

# Transport Puppet Module to interact with RestAPI
module Puppet::Transport # rubocop:disable Style/ClassAndModuleChildren
  # The main connection class to a NexusRestApi endpoint
  class NexusRestApi
    # Nexus refuses every known credential
    class AuthenticationError < RuntimeError; end
    # Nexus answers, but not yet as a running Nexus does (it starts)
    class UnavailableError < RuntimeError; end

    # Initialise this transport with a set of credentials
    def initialize(context, connection_info)
      @connection_info = connection_info
      @credentials = nil
      verify(context)
    end

    # Build the complete rest api uri, with the protocol and the base uri of the connection. `api` is
    # the path segment after /service/rest/: 'v1' for the public rest api, 'internal' for the endpoints
    # the Nexus web interface uses (some settings, like cleanup policies in the community edition, have
    # no public endpoint).
    def build_uri(endpoint, api = 'v1')
      URI("#{protocol}://#{@connection_info[:address]}:#{@connection_info[:port] || 8081}#{rest_base}#{api}/#{endpoint}")
    end

    # Return the options hash used by the http client: basic auth credentials and, over https, the
    # certificate authorities of the system beside the ones of Puppet
    def build_options(credentials = @credentials || [@connection_info[:username], unwrap(@connection_info[:password])])
      options = { basic_auth: { user: credentials[0], password: credentials[1] } }
      options[:include_system_store] = true if protocol == 'https'
      options
    end

    # JSON get request against the given api endpoint
    def get_request(_context, endpoint, api: 'v1')
      request(:get, build_uri(endpoint, api), headers: { 'Content-Type' => 'application/json' })
    end

    # Plaintext put request against the given api endpoint
    def put_request_text(_context, endpoint, data)
      request(:put, build_uri(endpoint), data, headers: { 'Content-Type' => 'text/plain' })
    end

    # JSON put request against the given api endpoint
    def put_request(_context, endpoint, data, api: 'v1')
      request(:put, build_uri(endpoint, api), Puppet::Util::Json.dump(data), headers: { 'Content-Type' => 'application/json' })
    end

    # Plaintext post request against the given api endpoint
    def post_request_text(_context, endpoint, data, api: 'v1')
      request(:post, build_uri(endpoint, api), data, headers: { 'Content-Type' => 'text/plain' })
    end

    # JSON post request against the given api endpoint
    def post_request(_context, endpoint, data, api: 'v1')
      request(:post, build_uri(endpoint, api), Puppet::Util::Json.dump(data), headers: { 'Content-Type' => 'application/json' })
    end

    # JSON delete request against the given api endpoint
    def delete_request(_context, endpoint, api: 'v1')
      request(:delete, build_uri(endpoint, api), headers: { 'Content-Type' => 'application/json' })
    end

    # Verifies that the stored credentials are valid, and that we can talk to the target
    def verify(context)
      context.debug("Checking connection to #{@connection_info[:address]}:#{@connection_info[:port]}")

      res = get_request(context, 'status')
      raise AuthenticationError, 'authentication error' if res.code == 401
      raise UnavailableError, "Nexus answered #{res.code} to its status" unless res.success?
    end

    # Retrieve facts from the target and return in a hash
    def facts(_context)
      {}
    end

    # Close the connection and release all resources
    def close(_context)
      @client = nil
    end

    private

    # The credentials to try, in order: the configured password, the previous one (when the admin
    # password changes, Nexus still has it until the admin user is updated) and the initial admin
    # password of a new installation, read only when it is needed
    def candidates
      list = [[@connection_info[:username], unwrap(@connection_info[:password])]]
      list << [@connection_info[:username], unwrap(@connection_info[:previous_password])] if @connection_info[:previous_password]
      list + initial_credentials
    end

    def initial_credentials
      tmp_pw_file = @connection_info[:tmp_pw_file]
      return [] unless tmp_pw_file && File.exist?(tmp_pw_file)

      [['admin', File.read(tmp_pw_file).strip]]
    rescue SystemCallError
      []
    end

    def unwrap(value)
      value.respond_to?(:unwrap) ? value.unwrap : value
    end

    def protocol
      (@connection_info[:protocol] || 'http').to_s
    end

    # The path before the api segment: the base uri of the public rest api ('/service/rest/v1/' unless
    # Nexus runs under a context path) without its 'v1/'
    def rest_base
      base = (@connection_info[:uri] || '/service/rest/v1/').to_s
      base = "/#{base}" unless base.start_with?('/')
      base = "#{base}/" unless base.end_with?('/')
      base.sub(%r{v1/\z}, '')
    end

    # A request with the credentials that work: refused (401), it is sent again with the others,
    # and the ones Nexus accepts are kept for the next requests
    def request(method, uri, *body, headers:)
      first = @credentials || [@connection_info[:username], unwrap(@connection_info[:password])]
      res = Puppet.runtime[:http].send(method, uri, *body, headers: headers, options: build_options(first))
      return res unless res.code == 401

      (candidates - [first]).each do |credentials|
        res = Puppet.runtime[:http].send(method, uri, *body, headers: headers, options: build_options(credentials))
        next if res.code == 401

        @credentials = credentials
        return res
      end
      res
    end
  end
end
