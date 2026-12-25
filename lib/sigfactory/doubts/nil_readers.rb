# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "../parameters"
require_relative "../receivers"
require_relative "../results"
require_relative "../trees"

module Sigfactory
  # The readers of Ruby's own classes that give nil where their signature in
  # RBS names a class alone. Some hold nil until something sets them, as the
  # `local_host` of a new `Net::HTTP` does. Others give back what the object
  # was given, as `Net::HTTP.new(name).address` does: `new` takes a nil without
  # a word, and the checkers let a value of no known type through. Pure: the
  # checker's calls and the texts in, the wrong ones out. It knows Prism and
  # nothing of files, Rails, or Steep.
  #
  # The names come from a run of Ruby 3.4.10 with rbs 4.3.0. It built an object
  # of each class of the core and the standard library, once with a plain value
  # for each argument and once with a nil in each place, gave each writer a
  # nil, and asked each reader. What the checkers' signatures already say to be
  # nil, as `Exception#backtrace`, is left out.
  module NilReaders
    # @rbs readers: Hash[String, Array[String]]
    #: (Hash[String, Array[String]]) -> Set[String]
    def self.named(readers) = readers.flat_map { |owner, names| names.map { "#{owner}##{_1}" } }.to_set
    private_class_method :named

    # Those that hold nil until something sets them.
    UNSET = named({
      "::Addrinfo" => %w[canonname],
      "::CGI::Cookie" => %w[name],
      "::Encoding::Converter" => %w[destination_encoding source_encoding],
      "::Encoding::InvalidByteSequenceError" => %w[destination_encoding destination_encoding_name error_bytes readagain_bytes source_encoding source_encoding_name],
      "::Encoding::UndefinedConversionError" => %w[destination_encoding destination_encoding_name error_char source_encoding source_encoding_name],
      "::LocalJumpError" => %w[reason],
      "::Net::HTTP" => %w[local_host local_port],
      "::Net::HTTPGenericRequest" => %w[uri],
      "::NoMethodError" => %w[args],
      "::OpenSSL::OCSP::Request" => %w[certid],
      "::OpenSSL::PKCS12" => %w[certificate key],
      "::OpenSSL::PKey::DH" => %w[p priv_key pub_key q],
      "::OpenSSL::PKey::DSA" => %w[g p priv_key pub_key q],
      "::OpenSSL::SSL::SSLContext" => %w[ca_file client_ca],
      "::Psych::Nodes::Node" => %w[children],
      "::RDoc::AnyMethod" => %w[call_seq line params],
      "::RDoc::Comment" => %w[file location],
      "::RDoc::MethodAttr" => %w[arglists call_seq text],
      "::Resolv::DNS::Config" => %w[nameserver_port],
      "::Resolv::DNS::Resource" => %w[ttl],
      "::URI::LDAP" => %w[dn filter scope],
      "::Zlib::GzipFile::Error" => %w[input]
    }).freeze #: Set[String]

    # Those that give back a nil the object was given.
    KEPT = named({
      "::ERB" => %w[lineno],
      "::IPAddr" => %w[family to_i],
      "::JSON::Fragment" => %w[json],
      "::Net::HTTP" => %w[address keep_alive_timeout open_timeout read_timeout write_timeout],
      "::OpenSSL::ASN1::ASN1Data" => %w[tag tag_class],
      "::OpenSSL::ASN1::BitString" => %w[unused_bits value],
      "::OpenSSL::ASN1::Enumerated" => %w[value],
      "::OpenSSL::ASN1::GeneralString" => %w[value],
      "::OpenSSL::ASN1::GeneralizedTime" => %w[value],
      "::OpenSSL::ASN1::GraphicString" => %w[value],
      "::OpenSSL::ASN1::IA5String" => %w[value],
      "::OpenSSL::ASN1::ISO64String" => %w[value],
      "::OpenSSL::ASN1::Integer" => %w[value],
      "::OpenSSL::ASN1::NumericString" => %w[value],
      "::OpenSSL::ASN1::ObjectId" => %w[value],
      "::OpenSSL::ASN1::OctetString" => %w[value],
      "::OpenSSL::ASN1::PrintableString" => %w[value],
      "::OpenSSL::ASN1::Sequence" => %w[value],
      "::OpenSSL::ASN1::T61String" => %w[value],
      "::OpenSSL::ASN1::UTCTime" => %w[value],
      "::OpenSSL::ASN1::UTF8String" => %w[value],
      "::OpenSSL::ASN1::UniversalString" => %w[value],
      "::OpenSSL::ASN1::VideotexString" => %w[value],
      "::OpenURI::HTTPError" => %w[io],
      "::OpenURI::HTTPRedirect" => %w[uri],
      "::OptionParser" => %w[default_argv summary_indent summary_width],
      "::PrettyPrint" => %w[maxwidth newline],
      "::Psych::Nodes::Alias" => %w[anchor],
      "::Psych::Nodes::Document" => %w[tag_directives version],
      "::Psych::Nodes::Mapping" => %w[style],
      "::Psych::Nodes::Scalar" => %w[style value],
      "::Psych::Nodes::Sequence" => %w[style],
      "::Psych::Nodes::Stream" => %w[encoding],
      "::RDoc::Alias" => %w[name old_name],
      "::RDoc::Attr" => %w[rw],
      "::RDoc::Comment" => %w[format],
      "::RDoc::Constant" => %w[name value visibility],
      "::RDoc::MethodAttr" => %w[name],
      "::RDoc::Mixin" => %w[name],
      "::RDoc::TopLevel" => %w[full_name relative_name],
      "::Resolv::DNS::Message" => %w[aa id opcode qr ra rcode rd tc],
      "::Resolv::DNS::Requester::ConnectedUDP::Sender" => %w[data],
      "::Resolv::DNS::Requester::TCP::Sender" => %w[data],
      "::Resolv::DNS::Requester::UnconnectedUDP::Sender" => %w[data],
      "::Resolv::DNS::Resource::DomainName" => %w[name],
      "::Resolv::DNS::Resource::Generic" => %w[data],
      "::Resolv::DNS::Resource::HINFO" => %w[cpu os],
      "::Resolv::DNS::Resource::MINFO" => %w[emailbx rmailbx],
      "::Resolv::DNS::Resource::MX" => %w[exchange preference],
      "::Resolv::DNS::Resource::SOA" => %w[expire minimum mname refresh retry rname serial],
      "::Resolv::LOC::Alt" => %w[altitude],
      "::Resolv::LOC::Size" => %w[scalar],
      "::Ripper::Lexer::Elem" => %w[event pos state tok],
      "::StringIO" => %w[string],
      "::URI::LDAP" => %w[attributes]
    }).freeze #: Set[String]

    # The methods that return the nil they were given.
    HANDED_BACK = %w[
      ::Object.yaml_tag ::OptionParser#set_banner ::OptionParser#set_program_name ::OptionParser#set_summary_indent
      ::OptionParser#set_summary_width ::OptionParser#summarize
    ].to_set.freeze #: Set[String]

    # What gives an object its values: a method of the class itself, the
    # `initialize` that a class below calls, and a writer.
    GIVES = /\A(?<owner>[\w:]+)(?:\.\w+|#initialize|#set_\w+|#\w+=)\z/ #: Regexp

    # What runs a method by a name, or writes the object itself.
    SENT = %w[send __send__ public_send method public_method instance_variable_set instance_eval instance_exec].freeze #: Array[String]

    # A class in a type.
    CLASS = /::[A-Z]\w*(?:::[A-Z]\w*)*/ #: Regexp

    # The readers whose nil the signature does not say, by the names that the
    # checkers give what a call reached. An object may be built by the `new` of
    # a class above its own, which lies in the same namespace, as each kind of
    # node of Psych does: so a nil given to one class of a namespace counts
    # for the others there. What a class of the project gives in its `super`
    # is in no call, and a value by a name that is sent may go to any writer.
    # @rbs calls: Array[Parameters::Call]
    # @rbs hierarchy: Receivers::Hierarchy
    # @rbs written: Set[String] -- the names of `written`
    #: (Array[Parameters::Call], Receivers::Hierarchy, Set[String]) -> Set[String]
    def self.of(calls, hierarchy, written)
      spaces = calls.select { may_give_nil?(_1) }.flat_map { givers(_1, hierarchy) }.to_set { space(_1) }
      calls.each { |call| spaces.merge(Results.arms(call.receiver_type.to_s).map { space(above(_1, hierarchy)) }) if SENT.include?(call.name) }
      hierarchy.parents.each { |name, parent| spaces << space(above(name, hierarchy)) if parent }
      return UNSET if spaces.empty? && written.empty?

      UNSET | KEPT.select { spaces.include?(space(_1[/\A[^#]+/].to_s)) || written.include?(_1[/[^#]+\z/].to_s) }
    end

    # The names of the writers that the texts call in a form that is in none of
    # the checker's calls: `http.read_timeout, http.port = times`, a `for`, and
    # `http.read_timeout &&= time`.
    # @rbs texts: Array[String]
    #: (Array[String]) -> Set[String]
    def self.written(texts)
      texts.each_with_object(Set.new) do |text, found| #$ Set[String]
        tree = Trees.of(text).value
        found.merge(Trees.once(tree, :nil_readers_written) do
          Trees.nodes(tree).filter_map do |node|
            case node
            when Prism::CallTargetNode then node.name.to_s.delete_suffix("=")
            when Prism::CallOrWriteNode, Prism::CallAndWriteNode, Prism::CallOperatorWriteNode then node.read_name.to_s
            end
          end
        end)
      end
    end

    # What a call gives, where its signature does not say it.
    # @rbs call: Parameters::Call
    # @rbs readers: Set[String]
    #: (Parameters::Call, Set[String]) -> String?
    def self.why(call, readers)
      return "nil until something sets it, or the nil that its object was given" if call.reached.any? { readers.include?(_1) }

      return "the nil it was given" if call.reached.any? { HANDED_BACK.include?(_1) } && may_give_nil?(call)

      # The checkers do not list what `&:string` calls on each.
      type = call.receiver_type.to_s.gsub(/singleton\([^)]*\)/, "")
      return unless type.match?(/[\[{]/) || %w[then yield_self].include?(call.name)

      held = type.scan(CLASS).to_set #: Set[String]
      "what `&:name` reads of its object" if readers.any? { held.include?(_1[/\A[^#]+/].to_s) }
    end

    # The classes that a call gives values. A checker that refuses the call
    # names no method for it, so the type of the receiver says the class, or
    # the one above it that the project does not define.
    # @rbs call: Parameters::Call
    # @rbs hierarchy: Receivers::Hierarchy
    #: (Parameters::Call, Receivers::Hierarchy) -> Array[String]
    def self.givers(call, hierarchy)
      reached = call.reached
      if reached.empty?
        reached = Results.arms(call.receiver_type.to_s).map do |type|
          name = type[/\Asingleton\((.+)\)\z/, 1]
          "#{above(name || type, hierarchy)}#{name ? "." : "#"}#{call.name}"
        end
      end
      reached.filter_map { _1.match(GIVES)&.[](:owner) }
    end
    private_class_method :givers

    # @rbs name: String
    # @rbs hierarchy: Receivers::Hierarchy
    #: (String, Receivers::Hierarchy) -> String
    def self.above(name, hierarchy)
      seen = Set.new([name]) #: Set[String]
      while (parent = hierarchy.parents[name.delete_prefix("::")] || hierarchy.parents[name]) && seen.add?(parent)
        name = parent
      end
      name.start_with?("::") ? name : "::#{name}"
    end
    private_class_method :above

    # The namespace of a class, or the class where it lies in none.
    # @rbs owner: String
    #: (String) -> String
    def self.space(owner) = owner[/\A(.+)::\w+\z/, 1] || owner
    private_class_method :space

    # Whether one of the values that a call gives may be nil.
    # @rbs call: Parameters::Call
    #: (Parameters::Call) -> bool
    def self.may_give_nil?(call)
      !call.spread.nil? || [*call.arguments.map(&:last), *call.keywords.values].any? { |type| type.end_with?("?") || Results.arms(type).any? { %w[nil untyped top].include?(_1) } }
    end
    private_class_method :may_give_nil?
  end
end
