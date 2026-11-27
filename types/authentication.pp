# @summary The credentials of the remote of a proxy repository
#
# The password may be Sensitive, and so may the whole hash, which keeps the password out of the
# catalog stored by PuppetDB too.
type Nexus::Authentication = Struct[{
    type                 => Enum['username', 'ntlm'],
    username             => String[1],
    password             => Variant[String[1], Sensitive[String[1]]],
    Optional[ntlmHost]   => Optional[String[1]],
    Optional[ntlmDomain] => Optional[String[1]],
}]
