# @summary A forward proxy of the outbound http client
#
# The password may be Sensitive, and so may the whole hash, which keeps the password out of the
# catalog stored by PuppetDB too.
type Nexus::Proxy = Struct[{
    host               => Stdlib::Host,
    port               => Stdlib::Port,
    Optional[username] => String[1],
    Optional[password] => Variant[String[1], Sensitive[String[1]]],
}]
