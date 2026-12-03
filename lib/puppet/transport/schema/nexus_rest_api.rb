# frozen_string_literal: true

require 'puppet/resource_api'

Puppet::ResourceApi.register_transport(
  name: 'nexus_rest_api',
  desc: <<-EOS,
      This transport provides Puppet with the capability to connect to nexus repository manager rest api targets.
  EOS
  features: [],
  connection_info: {
    address: {
      type: 'String',
      desc: 'The hostname or IP address to connect to for this target.'
    },
    port: {
      type: 'Optional[Integer]',
      desc: 'The port to connect to. Defaults to 8081',
      default: 8081
    },
    protocol: {
      type: 'Optional[Enum[http,https]]',
      desc: 'The protocol used to connect to the rest api. Defaults to http. Over https, the certificate is checked against the certificate authorities of Puppet and of the system.',
      default: 'http'
    },
    uri: {
      type: 'Optional[String]',
      desc: 'The base uri of the public rest api, "/service/rest/v1/" by default; "/nexus/service/rest/v1/" for a Nexus under the context path /nexus.',
      default: '/service/rest/v1/'
    },
    username: {
      type: 'String',
      desc: 'The name of the user to authenticate as.'
    },
    password: {
      type: 'String',
      desc: 'The password for the user.',
      sensitive: true
    },
    previous_password: {
      type: 'Optional[String]',
      desc: 'The previous password of the user, tried when the password is refused: Nexus has it until the user is updated.',
      sensitive: true
    },
    tmp_pw_file: {
      type: 'Optional[String]',
      desc: 'Path of the file which will contain the initial admin password.',
      behaviour: :parameter
    }
  },
)
