# frozen_string_literal: true
# rbs_inline: enabled

require "rbs"
require "set"

module Sigfactory
  # Whether a call that the checker refused still gives what its method
  # declares. The checker refuses `URI.parse(name)` where `name` may be nil,
  # and a refused call is no evidence for a result. But the nil decides only
  # whether the method raises: when the call gives a value, it is one of the
  # method's own.
  #
  # That is so for a method of Ruby's own signatures, which say every type a
  # method returns. A gem's method may give nil back for a nil, as a
  # sanitizer does, while its signature names the String alone. It is so
  # only for a value of nil and Ruby's plain classes: another object can
  # change what an operator gives, as `date + 5.hours` gives a time.
  #
  # It knows no checker. It reads types as the text a checker prints.
  module NilArguments
    # The one diagnostic about a value the method does not take.
    ID = "Ruby::ArgumentTypeMismatch" #: String

    # The classes whose values change no result of a method of Ruby's.
    PLAIN = %w[nil ::String ::Symbol ::Integer ::Float].freeze #: Array[String]

    ROOTS = [RBS::EnvironmentLoader::DEFAULT_CORE_ROOT, RBS::Repository::DEFAULT_STDLIB_ROOT].map { "#{_1.expand_path}/" }.freeze #: Array[String]

    # Whether a refused value is nil, or a plain one that may be nil.
    # @rbs type: String
    #: (String) -> bool
    def self.plain?(type)
      arms = type.delete_prefix("(").delete_suffix(")").split(" | ")
      arms = [*arms.map { _1.delete_suffix("?") }, "nil"] if type.end_with?("?")
      arms.include?("nil") && (arms - PLAIN).empty?
    end

    # The type of the refused value, as the diagnostic's first line names it.
    # @rbs header: String
    #: (String) -> String?
    def self.refused_type(header) = header[/\ACannot pass a value of type `([^`]+)` as an argument/, 1]

    # Whether a signature file is one that ships with RBS for Ruby itself.
    # @rbs path: String
    #: (String) -> bool
    def self.rubys?(path) = ROOTS.any? { File.expand_path(path).start_with?(_1) }

    # The methods that answer a nil with a value outside their signature:
    # some hand back what they were given, and some have nothing to say for a
    # nil. They come from a run of every public method of Ruby's core and
    # standard library with a nil for each argument (Ruby 3.4.10, rbs 4.3.0),
    # so the names count on any class.
    HANDED_BACK = %w[escapeElement escape_element unescapeElement unescape_element yaml_tag set_banner set_program_name set_summary_indent set_summary_width
                     summarize set_range range= register_scheme allocation_sourcefile allocation_sourceline allocation_class_path allocation_method_id
                     allocation_generation].to_set.freeze #: Set[String]

    # With them, the ones whose overload with fewer arguments a nil reaches.
    ANSWER_NIL = (HANDED_BACK | %w[max min div dump]).freeze #: Set[String]

    # Whether a method that a call hands an untyped value, which may be nil,
    # is one of them, as `yaml_tag(got)` is. A method of the app's own of the
    # name says itself what it gives.
    # @rbs name: String -- the method as a call names it ("::Object.yaml_tag")
    # @rbs file: String -- the signature file that declares it
    #: (String, String) -> bool
    def self.handed_back?(name, file) = HANDED_BACK.include?(name[/[^#.]+\z/].to_s) && rubys?(file)

    # The readers whose signature leaves a nil out that some object of the
    # class gives: one made with a nil, or one that has not got that far, as
    # `Net::HTTP.new("shop.example").local_host` before it connects. They come
    # from a run of every reader on an object of each class made with a nil
    # for each argument (Ruby 4.0.6, rbs 4.3.0). A class, then its readers.
    READERS = <<~NAMES.lines.flat_map { |line| (owner, *names = line.split) && names.map { "#{owner}##{_1}" } }.to_set.freeze #: Set[String]
      ::Addrinfo canonname
      ::Encoding::InvalidByteSequenceError destination_encoding destination_encoding_name error_bytes source_encoding source_encoding_name
      ::Encoding::UndefinedConversionError destination_encoding destination_encoding_name error_char source_encoding source_encoding_name
      ::File to_path
      ::IPAddr family to_i
      ::LocalJumpError reason
      ::Net::HTTP address local_host local_port
      ::Net::HTTPGenericRequest method uri
      ::OptionParser summary_indent summary_width
      ::PrettyPrint maxwidth newline output
      ::Resolv::DNS::Config nameserver_port
      ::Resolv::DNS::Message id
      ::Resolv::DNS::Requester::ConnectedUDP::Sender data
      ::Resolv::DNS::Requester::TCP::Sender data
      ::Resolv::DNS::Requester::UnconnectedUDP::Sender data
      ::Resolv::DNS::Resource ttl
      ::Resolv::DNS::Resource::DomainName name
      ::Resolv::DNS::Resource::Generic data
      ::Resolv::DNS::Resource::HINFO cpu os
      ::Resolv::DNS::Resource::MINFO emailbx
      ::Resolv::DNS::Resource::MX exchange
      ::Resolv::DNS::Resource::SOA expire minimum mname refresh retry rname serial
      ::Resolv::LOC::Alt altitude
      ::Resolv::LOC::Size scalar
      ::StringIO string
      ::Zlib::GzipFile to_io
      ::Zlib::GzipFile::Error input
    NAMES

    # Whether what a method of Ruby's returns may be nil against its
    # signature, whatever it is given.
    # @rbs name: String -- the method as a call names it ("::Net::HTTP#address")
    #: (String) -> bool
    def self.nil_reader?(name) = READERS.include?(name)

    # Whether every overload that the call can reach returns one type that no
    # argument makes. Many a method takes a nil for an argument that was not
    # given, as `[1, 2].max(nil)` gives an element, so the overloads that take
    # fewer arguments count too. A question is left out: `date === nil` gives
    # nil, where its signature says bool.
    # @rbs name: String
    # @rbs overloads: Array[Overloads::Overload]
    # @rbs shapes: Array[Overloads::Call]
    #: (String, Array[Overloads::Overload], Array[Overloads::Call]) -> bool
    def self.settled?(name, overloads, shapes)
      return false if ANSWER_NIL.include?(name) || name.end_with?("=")

      fewer = shapes.flat_map { |shape| (0..shape.positionals).flat_map { |count| [shape.keywords, *shape.keywords.map { [_1] }, shape.keywords.take(0)].uniq.map { shape.with(positionals: count, keywords: _1) } } }
      reached = overloads.select { |overload| fewer.any? { Overloads.reachable?(overload, _1) } }
      return false if reached.empty? || reached.uniq(&:returns).size > 1

      reached.none? { _1.any || _1.returns == "bool" || _1.returns.start_with?(Overloads::GENERIC) } && shapes.all? { Overloads.agree?(overloads, _1) }
    end
  end
end
