# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "rbconfig"
require "set"
require_relative "tree_digest"

module Sigfactory
  # Says, inside a booted app, what `x.nil?` and its like give for any x at
  # all: every body that answers the name in the process is read, and the
  # answer is the union of what they give. A name with one body that is not
  # read to its end is held, with the place of that body.
  #
  # A body answers a name in two ways: a class or a module defines it, or a
  # class has no public method of the name and answers it by method_missing.
  # The second is asked of each class and not of its ancestors, since a proxy
  # may keep Kernel and undefine its methods.
  #
  # The reader knows Prism and nothing of Rails. It lists the forms that show
  # what a body gives, never the ones that are strange, so another form holds
  # the name. EveryValue asks the app's texts what the boot does not show.
  class EveryAnswer
    # The names, each with how many arguments a call passes.
    NAMES = {
      "!" => 0, "!=" => 1, "equal?" => 1, "is_a?" => 1, "kind_of?" => 1, "instance_of?" => 1, "nil?" => 0, "present?" => 0, "blank?" => 0
    }.freeze #: Hash[String, Integer]

    MISSING = "method_missing" #: String

    # What Ruby's own methods, and those of a compiled library, give. No text
    # of theirs is there to read. Array#empty? is what Array#blank? is an
    # alias of. Active Record's promise takes Kernel's `is_a?` for itself,
    # and the two classes of the AWS SDK are a Hash and an Array.
    COMPILED = %w[
      BasicObject#! BasicObject#!= BasicObject#equal? Kernel#is_a? Kernel#kind_of? Kernel#instance_of? Kernel#nil? NilClass#nil?
      Hash#empty? Array#empty? Symbol#empty? String#empty? Nokogiri::XML::Node#blank?
      ActiveRecord::Promise#is_a? Aws::Xml::DefaultMap#empty? Aws::Xml::DefaultList#empty?
    ].to_set.freeze #: Set[String]

    # The methods that only raise.
    RAISING = /\A(?:BasicObject#method_missing|Ractor::MovedObject#.+)\z/ #: Regexp

    # The bodies that someone read and that the reader does not follow, by
    # the digest of the def, each with why it gives true or false.
    REVIEWED = {
      # Module#== answers for a class, and Kernel#is_a? raises for the rest.
      "ActiveSupport::TimeWithZone#is_a?" => %w[cefc38a5453f268888632d69ca993d640fb07508a73a4667f0ceb8dda064896e],
      "ActiveSupport::Duration#is_a?" => %w[4dfa0cec8a62455acc25f18605e17999b471a0fe5627c2cb32e7e0b9752b8f0f],
      "ActiveSupport::Duration#instance_of?" => %w[f894d3b78caf24b15f4aba398485b2cc8e8821e0907cb93b465e6fb0e8e52ebd],
      # String#empty? and Regexp#match?.
      "String#blank?" => %w[a5fd1bef5f3e4bb1edb8d541d792677d83b599621d64eb7327786bcd72b43592 30a7241685a34e032a753fde1f6be4cb51900081c0326a12415567d004595c4e 10078fbb3a36349eec00d5e13dd90ae4dc967bb4a00159d44a41cd75dec4dd23],
      # String#empty? of the path.
      "Pathname#blank?" => %w[c47bfe17e40091fa01e4ad584c56239b6de2f3cc2bce5dde6bd69fcb335c45db],
      # Array#empty? of a list that the initializer builds.
      "ActiveRecord::DatabaseConfigurations#empty?" => %w[29ecb4ccc972176e87daba329eda44d48cb2e27809cd3d2b75878190fb7fb97a],
      # Each hands the name on to the object it holds, and gives what that one
      # gives. Minitest's mock gives what a test told it to for a name that
      # the test spells, which EveryValue asks the texts for.
      "ConnectionPool::Wrapper#method_missing" => %w[3e8d46eba33e41633a7076082b41a7be37bea1a80d0d3ea428a4652fe0f8912c dd67554eb761889ccd5a006b91fe81d65632644b9c1899bdf3b43d4873c52ec8],
      "Bundler::ConnectionPool::Wrapper#method_missing" => %w[3e8d46eba33e41633a7076082b41a7be37bea1a80d0d3ea428a4652fe0f8912c],
      "Skiptrace::BindingLocations#method_missing" => %w[7fdcb0629565366dba9cbf9dd6b84b3b782a41b0db7a4931547ea78529e67c78],
      "RSpec::Rails::ViewRendering::EmptyTemplateResolver::ResolverDecorator#method_missing" => %w[eb76cefc7cc767525b27fd9dc0e1a757f95c76326216e767dc5ef8871ceaeddd],
      "RSpec::Matchers::MatcherDelegator#method_missing" => %w[2c5889586110cd265572e424b47664a19b2036769e4c031298caeb809e8b5d25],
      "Minitest::Mock#method_missing" => %w[
        74b1d5d47ed59bdee84d66e40d55ae76dbbed1fba0f07115ec4975b90dc94ddc 8ff2f383948af6d1df2cd88237f2dd6804bb20279dec1b2a48fc39db1d215c27
        f9a33e2c5ce3706cb3908d3c8ca3951dc9ecb7debeeee0e0ed9c95c6aaa8ecf7 fbf2af7a30b0af3a2daacb4a822da25b2f12c50b91a11c412c2bc8d0bb748fd3
        850e78290fa4da926f6d46ef74aebdc680f0bf92b845947ff7614ea09e1b1ff0
      ],
      # Module#== of a class, else what the method above gives.
      "Rake::FileList#is_a?" => %w[0f2d578c6480de3798a871d9e2fd1dae014cb7255213d19969eccf38f9bdddd4],
      "I18n::Backend::KeyValue::SubtreeProxy#is_a?" => %w[cfb776a133a5dc57ed0c95c06c4617a752766c30b90ec47ae0c27b7708575081],
      "I18n::Backend::KeyValue::SubtreeProxy#instance_of?" => %w[6544a8c496735d34ef48c772ad770eac0e26a8ce04ed7fe79ba48fdeb69a7c6f],
      "Zip::FileSystem::File::Stat#kind_of?" => %w[074e22358eb8d6db3365a1e3c55d1fbe2fcebe3a850df2078590de17ac770d21],
      "Zip::IOExtras::FakeIO#kind_of?" => %w[60199e4f1ace1cfa796487d3a973462867d7ab13d0edf8886c0d134ede377cde],
      "Pry::Method#is_a?" => %w[926cca6088c7d67fedfdaf022cd59c8988db9f14ff24a6dd3e5984b66eb97d4f],
      # File.exist?, and Array#any? of a list written there.
      "Gem::Package::FileSource#present?" => %w[49d997cce36a44c4d4b5741c6e3ca3e00cdcae1a9bf8fad668bcb19639b86b3f],
      "RSpec::Mocks::Implementation#present?" => %w[758d958eb5907fdd3f6bca5fcfd44c54c668e3b2fb4fc3508ba5651417a62314],
      # Array#include?, Array#all?, and a variable that initialize sets to
      # true or false.
      "Redis::Future#is_a?" => %w[e66ec3915e61c92091f1dd821c6e95582fc693a9e96c440df55220d6ffc25ac8],
      "Pry::Slop#present?" => %w[2dd2cbde0ae06ddaa2d024a225845b86562b87e41883048352c16096a1a9c81d],
      "UserAgent::Version#nil?" => %w[cc7b007d42dbdad0aaf21b52ec6e34dcb9ec48a536b0c81ea1c149d86d5a388c],
      # Array#empty? or String#empty? of a stripped word.
      "Launchy::Argv#blank?" => %w[6b0098112013ee702eb4f4e9ea8ed45cd036ae321219f1af43bedfe7a2d0675e],
      # String#== of names and paths, BasicObject#equal?, String#empty?,
      # Array#any? with a block, and an `||` that ends in false.
      "YARD::CodeObjects::Base#equal?" => %w[18439bc77553b1882cb0d1a9a0fe8ce7ddbcb8bfbb79896f354ad778cd319a5e],
      "YARD::CodeObjects::ExtraFileObject#==" => %w[dd5b6cb944f22fa700cab9cc4d6ddf9d2e4268a89ab565b663a75f8034a866f4],
      "YARD::Server::LibraryVersion#eql?" => %w[fa76be9859336d287c288f74faeec2a0e35f96af11843d12faa83af425092e81],
      "YARD::Tags::OverloadTag#is_a?" => %w[83f50584843c343e8931097de045edd38927ab08314ee49ea6dfab418a8c5bdc],
      "YARD::Docstring#blank?" => %w[8e6416803c9f9a3cf9ee36bcac4b9531ce26eeb455d0d57f3ee8974e4d12f421],
      # It gives nil only while its value stands for one that is not known
      # yet, in the statement that Active Record keeps for itself.
      "ActiveRecord::Relation::QueryAttribute#nil?" => %w[1f9638d9f7e59d93eaaf8c30276aab52ed70fe911879f5e3b022d83af74ade3c 0b35c9ff3469a5896f0b8eee94ff6650227054fee265aade333fd0ad717883b7]
    }.freeze #: Hash[String, Array[String]]

    # Libraries whose objects answer with something else, and that hand them
    # out in ways a text shows. The app's texts say whether one can be a
    # value there (EveryValue).
    APART = {
      "XPath" => /\AXPath::/,
      "Vips" => /\AVips::Image\b/,
      # `blank?` of a transaction gives the state it ended in, or nil.
      "ActiveRecord::Transaction" => /\AActiveRecord::Transaction\b/,
      # What `allow_any_instance_of(...).to receive(...)` gives.
      "RSpec::Mocks" => /\ARSpec::Mocks::AnyInstance::FluentInterfaceProxy\b/,
      # `is_a?` of an object that YARD has not resolved gives what Module#<=
      # gives, which may be nil.
      "YARD" => /\AYARD::CodeObjects::Proxy\b/,
      "Jbuilder" => /\AJbuilder/,
      "Builder" => /\A(?:Builder::|BlankSlate\z)/,
      "FactoryBot" => /\AFactoryBot::(?:DefinitionProxy|NullObject|Decorator)\b/,
      # `present?` of what it finds the server and the job runner by, which
      # it keeps in ScoutApm::Environment, gives `defined?`.
      "ScoutApm" => /\AScoutApm::\w+Integrations::/
    }.freeze #: Hash[String, Regexp]

    # A body the reader does not follow.
    class Unread < StandardError
    end

    # What one name gives: "bool", "bool?" (a bool or nil), or nil where a
    # body is held, with the place of it, and the libraries of APART whose
    # bodies are left out of it.
    Answer = Data.define(
      :gives, #: String?
      :held, #: String?
      :apart #: Array[String]
    )

    # A body in a file that the process has not loaded: the name it answers,
    # its key and place, its def, or nil where the text shows none, and
    # whether it is a method_missing. above is the superclass as written, for
    # a method_missing of a class that has Ruby's own methods by its own text.
    # hands says that a `delegate` line gives the method of another object.
    Later = Data.define(
      :key, #: String
      :place, #: [String, Integer]
      :node, #: Prism::DefNode?
      :result, #: Prism::ParseResult
      :missing, #: bool
      :above, #: String?
      :hands #: bool
    )

    # What a body gives by itself (:bool, :nil), and the names it asks of
    # another object, whose bodies are all read too.
    Read = Data.define(
      :kinds, #: Set[Symbol]
      :asks #: Set[String]
    )

    # @rbs @modules: Array[Module]
    # @rbs @files: Array[String]
    # @rbs @later: Hash[String, Array[Later]]?
    # @rbs @shown: ^(String) -> String
    # @rbs @columns: Hash[String, String]
    # @rbs @texts: Hash[String, Prism::ParseResult]
    # @rbs @reads: Hash[[String, Integer, String], Read]

    # Every class and module of the process. shown gives a path as the facts
    # may hold it. columns are the attributes of the models, each with one
    # that has it: Active Record writes `present?` for a column named present
    # at its first use. files are the Ruby files of the libraries that the
    # process has not loaded and may load later.
    # @rbs modules: Array[Module]
    # @rbs columns: Hash[String, String]
    # @rbs &shown: (String) -> String
    # @rbs files: Array[String]
    #: (Array[Module], ?columns: Hash[String, String], ?files: Array[String]) { (String) -> String } -> void
    def initialize(modules, columns: {}, files: [], &shown)
      @modules = modules
      @columns = columns
      @files = files
      @later = nil
      @shown = shown
      @texts = {} #: Hash[String, Prism::ParseResult]
      @reads = {} #: Hash[[String, Integer, String], Read]
    end

    # The names as a text writes them, and the forms by which a file may give
    # a value another body of one. Nearly every file calls some of them.
    WRITTEN = NAMES.keys.map { Regexp.escape(_1) }.join("|") #: String
    CHANGES = /\bdef\s+(?:[\w:]+\s*\.\s*)?(?:#{WRITTEN})|\balias\s+:?(?:#{WRITTEN})|:["']?(?:#{WRITTEN})|["'](?:#{WRITTEN})["']|\bBasicObject\b|\bundef(?:_method)?\b|\bremove_method\b|\bmethod_missing\b/n #: Regexp
    # The calls that make a method by a name they are handed, and the ones
    # that make none: def_callback names the ways of a walk (RuboCop).
    MAKERS = /\A(?:define_|def_(?:instance_)?delegator|(?:instance_)?delegate|attr)/ #: Regexp
    KEEPERS = %i[def_callback method_defined? module_function private protected public public_method_defined? remove_method respond_to? undef_method].freeze #: Array[Symbol]

    # What each name gives. A name that another one asks is held with it.
    #: () -> Hash[String, Answer]
    def answers
      read = NAMES.keys.to_h { [_1, of(_1)] }
      NAMES.keys.to_h do |name|
        reached = [name]
        reached.each { |each| reached.concat(read.fetch(each)[0].asks.to_a - reached) }
        held = reached.filter_map { read.fetch(_1)[1] }.first #: String?
        kinds = reached.map { read.fetch(_1)[0].kinds }.reduce(:|) || Set[]
        apart = reached.flat_map { read.fetch(_1)[2] }.uniq.sort
        gives = kinds.include?(:nil) ? "bool?" : "bool" unless held || kinds.empty?
        [name, Answer.new(gives: gives, held: held, apart: apart)]
      end
    end

    # What the body of a method gives. name is the name it answers, and
    # missing says that it is a method_missing asked for it.
    # @rbs node: Prism::DefNode
    # @rbs name: String
    # @rbs missing: bool
    #: (Prism::DefNode, String, ?missing: bool) -> Read
    def self.read(node, name, missing: false) = Body.new(node, name, missing).read

    private

    # The bodies of one name, joined, with the first place that is held and
    # the libraries that were left out.
    # @rbs name: String
    #: (String) -> [Read, String?, Array[String]]
    def of(name)
      kinds = Set.new #: Set[Symbol]
      asks = Set.new #: Set[String]
      apart = Set.new #: Set[String]
      column = @columns[name.delete_suffix("?")] if name.end_with?("?")
      held = "the column #{name.delete_suffix("?")} of #{column}" if column
      bodies(name).each do |mod, method, missing|
        library = APART.find { |_, pattern| named(method.owner)&.match?(pattern) }&.first
        next apart << library if library

        found = body(method, name, missing) or next
        kinds.merge(found.kinds)
        asks.merge(found.asks)
      rescue Unread
        held ||= "#{named(method.owner) || named(mod) || "a class with no name"}##{method.name}#{place(method)}"
      end
      later.fetch(name, []).each do |each|
        library = APART.find { |_, pattern| each.key.match?(pattern) }&.first
        next apart << library if library

        found = later_body(each, name) or next
        kinds.merge(found.kinds)
        asks.merge(found.asks)
      rescue Unread
        held ||= "#{each.key} (#{@shown.call(each.place[0])}:#{each.place[1]})"
      end
      [Read.new(kinds: kinds, asks: asks), held, apart.to_a]
    end

    # What a body of a file that is not loaded gives, nil for one that takes
    # no plain call.
    # @rbs body: Later
    # @rbs name: String
    #: (Later, String) -> Read?
    def later_body(body, name)
      return Read.new(kinds: Set[], asks: Set[name]) if body.hands

      node = body.node
      return Read.new(kinds: Set[:bool], asks: Set[]) if node.nil? && COMPILED.include?(body.key)
      raise Unread if node.nil?
      return if !body.missing && !takes?(node, NAMES.fetch(name))
      return Read.new(kinds: Set[:bool], asks: Set[name]) if REVIEWED.fetch(body.key, []).include?(digest(node, body.result))

      EveryAnswer.read(node, name, missing: body.missing)
    end

    # Whether a def takes a call with so many arguments and no block.
    # @rbs node: Prism::DefNode
    # @rbs count: Integer
    #: (Prism::DefNode, Integer) -> bool
    def takes?(node, count)
      given = node.parameters or return count.zero?
      return true if given.keywords.any?

      least = given.requireds.size + given.posts.size
      count >= least && (!given.rest.nil? || count <= least + given.optionals.size)
    end

    # The bodies of each name in the files that are not loaded. A class below
    # one without Ruby's own methods, whose text may stand in another file,
    # answers the names by its method_missing too.
    #: () -> Hash[String, Array[Later]]
    def later
      @later ||= begin
        found = {} #: Hash[String, Array[Later]]
        @files.each do |file|
          text = File.binread(file)
          next unless text.match?(CHANGES)

          result = Prism.parse(text)
          gather(result.value, "", file, result) { |name, body| (found[name] ||= []) << body }
        rescue SystemCallError
          next
        end
        unsettled = found.delete("") || []
        NAMES.each_key do |name|
          below = unsettled
          without = found.fetch(name, []).select(&:missing).to_set { last(_1.key.delete_suffix("##{MISSING}")) }
          without.merge(@modules.select { Class === _1 && !ask(_1, :public_method_defined?, name) }.filter_map { named(_1) }.map { last(_1) })
          loop do
            more = below.select { _1.above && without.include?(last(_1.above)) }
            break if more.empty?

            below -= more
            more.each do |each|
              (found[name] ||= []) << each
              without << last(each.key.delete_suffix("##{MISSING}"))
            end
          end
        end
        found
      end
    end

    # The last part of a constant's name.
    # @rbs name: String
    #: (String) -> String
    def last(name) = name[/\w*\z/].to_s

    # Gives each body with its name, and under the name "" a method_missing
    # of a class whose superclass may be one without Ruby's own methods.
    # @rbs node: Prism::Node
    # @rbs owner: String
    # @rbs file: String
    # @rbs result: Prism::ParseResult
    # @rbs &give: (String, Later) -> void
    # @rbs inside: bool
    #: (Prism::Node, String, String, Prism::ParseResult, ?inside: bool) { (String, Later) -> void } -> void
    def gather(node, owner, file, result, inside: false, &give)
      place = [file, node.location.start_line] #: [String, Integer]
      case node
      when Prism::ClassNode, Prism::ModuleNode
        owner = [owner, node.constant_path.slice].reject(&:empty?).join("::")
        above = node.is_a?(Prism::ClassNode) ? node.superclass&.slice : nil
        bare(node).each { |name, missing| give.call(name, Later.new(key: "#{owner}##{MISSING}", place: place, node: missing, result: result, missing: true, above: above, hands: false)) }
      when Prism::DefNode
        give.call(node.name.to_s, Later.new(key: "#{owner}##{node.name}", place: place, node: node, result: result, missing: false, above: nil, hands: false)) if NAMES.key?(node.name.to_s)
      when Prism::AliasMethodNode
        aliased(node.new_name, node.old_name, owner, place, result, &give)
      when Prism::CallNode
        made(node, owner, place, result, inside, &give)
      end
      inside ||= node.is_a?(Prism::DefNode)
      node.compact_child_nodes.each { gather(_1, owner, file, result, inside: inside, &give) }
    end

    # The bodies that a call makes by a name written in it: an alias of a def
    # of the same text, a `delegate`, else one that the text does not show.
    # Outside a def any call with no receiver may make one, since a library
    # has macros of its own.
    # @rbs node: Prism::CallNode
    # @rbs owner: String
    # @rbs place: [String, Integer]
    # @rbs result: Prism::ParseResult
    # @rbs inside: bool
    # @rbs &give: (String, Later) -> void
    #: (Prism::CallNode, String, [String, Integer], Prism::ParseResult, bool) { (String, Later) -> void } -> void
    def made(node, owner, place, result, inside, &give)
      given = node.arguments&.arguments || []
      return aliased(given.first, given[1], owner, place, result, &give) if node.name == :alias_method
      return unless node.name.to_s.match?(MAKERS) || (!inside && node.receiver.nil? && !KEEPERS.include?(node.name))

      given.each do |each|
        name = spelled(each)
        next aliased(each, nil, owner, place, result, &give) unless name && delegate?(node, name)

        give.call(name, Later.new(key: "#{owner}##{name}", place: place, node: nil, result: result, missing: false, above: nil, hands: true))
      end
    end

    # @rbs made: Prism::Node?
    # @rbs from: Prism::Node?
    # @rbs owner: String
    # @rbs place: [String, Integer]
    # @rbs result: Prism::ParseResult
    # @rbs &give: (String, Later) -> void
    #: (Prism::Node?, Prism::Node?, String, [String, Integer], Prism::ParseResult) { (String, Later) -> void } -> void
    def aliased(made, from, owner, place, result, &give)
      name = spelled(made)
      return unless name && NAMES.key?(name)

      old = spelled(from)
      nodes = [result.value] #: Array[Prism::Node]
      nodes.each { nodes.concat(_1.compact_child_nodes) }
      defs = nodes.select { |each| each.is_a?(Prism::DefNode) && each.name.to_s == old }
      node = defs.first
      give.call(name, Later.new(key: "#{owner}##{old || name}", place: place, node: defs.one? && node.is_a?(Prism::DefNode) ? node : nil, result: result, missing: false, above: nil, hands: false))
    end

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> String?
    def spelled(node) = node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode) ? node.unescaped : nil

    # The names that a class answers by method_missing, since its text takes
    # Ruby's own methods away, each with its method_missing where the text
    # shows one: with none, the call raises or runs the one of a class or a
    # module above, which is read where it stands. "" is given for a
    # method_missing alone.
    # @rbs node: Prism::ClassNode | Prism::ModuleNode
    #: (Prism::ClassNode | Prism::ModuleNode) -> Array[[String, Prism::DefNode?]]
    def bare(node)
      inside = [node.body].compact #: Array[Prism::Node]
      inside.each { |each| inside.concat(each.compact_child_nodes) unless each.is_a?(Prism::ClassNode) || each.is_a?(Prism::ModuleNode) || each.is_a?(Prism::DefNode) || others?(each) }
      missing = inside.find { |each| each.is_a?(Prism::DefNode) && each.name.to_s == MISSING }
      missing = nil unless missing.is_a?(Prism::DefNode)
      above = node.is_a?(Prism::ClassNode) ? node.superclass&.slice.to_s.delete_prefix("::") : nil
      # Ruby gives BasicObject itself these three.
      names = above == "BasicObject" && node.constant_path.slice != "Object" ? NAMES.keys - %w[! != equal?] : [] #: Array[String]
      mixed = false
      inside.each do |each|
        case each
        when Prism::UndefNode then names |= each.names.flat_map { |given| (name = spelled(given)) ? [name] : NAMES.keys }
        when Prism::CallNode
          mixed ||= each.name == :include && each.receiver.nil? && (each.arguments&.arguments || []).any? { !_1.slice.match?(/\A(?:::)?Kernel\z/) }
          next unless each.name == :undef_method && each.receiver.nil?

          names |= (each.arguments&.arguments || []).flat_map { |given| (name = spelled(given)) ? [name] : NAMES.keys }
        end
      end
      names &= NAMES.keys
      return missing ? [["", missing]] : [] if names.empty?
      return [] if missing.nil? && !mixed

      names.map { |name| [name, missing] }
    end

    # Whether the node runs a block for each symbol of a list written there,
    # and the list holds none of the names, as `[:gem].each { undef_method _1 }`.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def others?(node)
      return false unless node.is_a?(Prism::CallNode) && node.name == :each && (list = node.receiver).is_a?(Prism::ArrayNode)

      list.elements.all? { |each| (name = spelled(each)) && !NAMES.key?(name) }
    end

    # Each method that may run for a call of the name, with the class or the
    # module it was found on, and whether it is a method_missing. A
    # method_missing hands on to the next one above by super.
    # @rbs name: String
    #: (String) -> Array[[Module, UnboundMethod, bool]]
    def bodies(name)
      found = [] #: Array[[Module, UnboundMethod, bool]]
      seen = Set.new #: Set[untyped]
      @modules.each do |mod|
        method = method_of(mod, name)
        found << [mod, method, false] if method && method.owner.equal?(mod)
        next if !(Class === mod) || (method && ask(mod, :public_method_defined?, name))

        chain = [method_of(mod, MISSING)].compact
        chain.each do |missing|
          found << [mod, missing, true] if seen.add?([missing.owner.object_id, missing.source_location])
          above = missing.super_method
          chain << above if above
        end
      end
      found
    end

    # What a method gives, nil for one that gives nothing, since it raises
    # or takes no such call.
    # @rbs method: UnboundMethod
    # @rbs name: String
    # @rbs missing: bool
    #: (UnboundMethod, String, bool) -> Read?
    def body(method, name, missing)
      # A call with another number of arguments raises, or runs a method that
      # only bears the name: EveryValue asks the texts for one.
      count = NAMES.fetch(name)
      return if !missing && (method.arity.negative? ? count < -method.arity - 1 : count != method.arity)

      path, line = method.source_location
      key = "#{named(method.owner)}##{method.original_name}"
      return if key.match?(RAISING) && path.nil?

      return Read.new(kinds: Set[:bool], asks: Set[]) if path.nil? && (COMPILED.include?(key) || copied?(method))
      raise Unread if path.nil? || line.nil?
      # Ruby's Delegator, and each class that DelegateClass makes, sends the
      # call to the object it holds.
      return Read.new(kinds: Set[], asks: Set[name]) if delegator?(path)

      @reads[[path, line, name]] ||= written(path, line, method.original_name.to_s, key, name, missing, method.owner)
    end

    # @rbs path: String
    # @rbs line: Integer
    # @rbs original: String
    # @rbs key: String
    # @rbs name: String
    # @rbs missing: bool
    # @rbs owner: Module
    #: (String, Integer, String, String, String, bool, Module) -> Read
    def written(path, line, original, key, name, missing, owner)
      result = @texts[path] ||= Prism.parse_file(path)
      nodes = [result.value] #: Array[Prism::Node]
      found = [] #: Array[Prism::Node]
      nodes.each do |node|
        nodes.concat(node.compact_child_nodes)
        found << node if node.location.start_line == line && ((node.is_a?(Prism::DefNode) && node.name.to_s == original) || delegate?(node, original) || proxy?(node, owner))
      end
      raise Unread unless result.success? && found.size == 1

      node = found.fetch(0)
      return Read.new(kinds: Set[], asks: Set[name]) unless node.is_a?(Prism::DefNode)
      return Read.new(kinds: Set[:bool], asks: Set[name]) if REVIEWED.fetch(key, []).include?(digest(node, result))

      EveryAnswer.read(node, name, missing: missing)
    rescue SystemCallError
      raise Unread
    end

    # A `delegate` line of Active Support's that gives the method of the same
    # name of another object, and nothing where that object is nil.
    # @rbs node: Prism::Node
    # @rbs name: String
    #: (Prism::Node, String) -> bool
    def delegate?(node, name)
      return false unless node.is_a?(Prism::CallNode) && node.name == :delegate && node.receiver.nil? && NAMES.key?(name)
      return false unless ask(Module, :instance_method, :delegate).source_location&.first.to_s.end_with?("/active_support/core_ext/module/delegation.rb")

      *names, options = node.arguments&.arguments || []
      names.any? { _1.is_a?(Prism::SymbolNode) && _1.unescaped == name } && options.is_a?(Prism::KeywordHashNode) &&
        options.elements.all? { |pair| pair.is_a?(Prism::AssocNode) && (key = pair.key).is_a?(Prism::SymbolNode) && key.unescaped == "to" }
    rescue NameError
      false
    end

    # Whether the call made the class, as Active Support's own DelegateClass
    # does with a method for each of the class it is handed, which calls the
    # method of the same name on the object that it holds.
    # @rbs node: Prism::Node
    # @rbs owner: Module
    #: (Prism::Node, Module) -> bool
    def proxy?(node, owner)
      return false unless node.is_a?(Prism::CallNode) && node.name == :DelegateClass && Class === owner

      above = ask(owner, :ancestors)[1] #: Module?
      !above.nil? && named(above) == "ActiveSupport::Delegation::ClassDelegator"
    end

    # @rbs node: Prism::DefNode
    # @rbs result: Prism::ParseResult
    #: (Prism::DefNode, Prism::ParseResult) -> String?
    def digest(node, result)
      TreeDigest.of(node, result.source.source.encoding)
    rescue TreeDigest::Unknown
      nil
    end

    # Whether the method is Kernel's, in the copy of it with no name that
    # Delegator holds.
    # @rbs method: UnboundMethod
    #: (UnboundMethod) -> bool
    def copied?(method)
      defined?(::Delegator) && named(method.owner).nil? && ask(::Delegator, :ancestors).any? { _1.equal?(method.owner) } && COMPILED.include?("Kernel##{method.original_name}")
    end

    # @rbs path: String
    #: (String) -> bool
    def delegator?(path) = File.basename(path) == "delegate.rb" && [RbConfig::CONFIG["rubylibdir"], *Gem.loaded_specs["delegate"]&.full_require_paths].include?(File.dirname(path))

    # @rbs mod: Module
    # @rbs question: Symbol
    # @rbs *given: untyped
    #: (Module, Symbol, *untyped) -> untyped
    def ask(mod, question, *given) = Module.instance_method(question).bind_call(mod, *given)

    # @rbs mod: Module
    # @rbs name: String
    #: (Module, String) -> UnboundMethod?
    def method_of(mod, name)
      ask(mod, :instance_method, name)
    rescue NameError
      nil
    end

    # @rbs mod: Module
    #: (Module) -> String?
    def named(mod) = ask(mod, :name)

    # @rbs method: UnboundMethod
    #: (UnboundMethod) -> String
    def place(method)
      path, line = method.source_location
      path ? " (#{@shown.call(path)}:#{line})" : ""
    end

    # What the body of one def gives.
    class Body
      # @rbs @node: Prism::DefNode
      # @rbs @name: String
      # @rbs @missing: bool
      # @rbs @asks: Set[String]

      # The ways to call a method by a name in hand.
      SENDS = %i[__send__ send public_send].freeze #: Array[Symbol]

      # @rbs node: Prism::DefNode
      # @rbs name: String
      # @rbs missing: bool
      #: (Prism::DefNode, String, bool) -> void
      def initialize(node, name, missing)
        @node = node
        @name = name
        @missing = missing
        @asks = Set.new #: Set[String]
      end

      #: () -> Read
      def read
        kinds = value(@node.body)
        nodes = [@node.body].compact #: Array[Prism::Node]
        nodes.each do |each|
          # A block of the method may return for it.
          nodes.concat(each.compact_child_nodes) unless each.is_a?(Prism::DefNode) || each.is_a?(Prism::LambdaNode)
          next unless each.is_a?(Prism::ReturnNode)

          given = each.arguments&.arguments || []
          raise Unread if given.size > 1

          kinds |= value(given.first)
        end
        Read.new(kinds: kinds, asks: @asks)
      end

      private

      # What a node gives: true or false, nil, or nothing where it asks
      # another body or raises.
      # @rbs node: Prism::Node?
      #: (Prism::Node?) -> Set[Symbol]
      def value(node)
        case node
        when nil, Prism::NilNode then Set[:nil]
        when Prism::TrueNode, Prism::FalseNode then Set[:bool]
        when Prism::ParenthesesNode then value(node.body)
        when Prism::StatementsNode then value(node.body.last)
        when Prism::ElseNode then value(node.statements)
        when Prism::IfNode then value(node.statements) | value(node.subsequent)
        when Prism::UnlessNode then value(node.statements) | value(node.else_clause)
        when Prism::BeginNode then begun(node)
        when Prism::AndNode then failing(node.left) | value(node.right)
        when Prism::OrNode then (value(node.left) - [:nil]) | value(node.right)
        when Prism::ReturnNode then Set[]
        when Prism::SuperNode, Prism::ForwardingSuperNode then above
        when Prism::CallNode then called(node)
        else raise Unread
        end
      end

      # The end of the body or of its else, and of each rescue. What an
      # ensure gives is dropped.
      # @rbs node: Prism::BeginNode
      #: (Prism::BeginNode) -> Set[Symbol]
      def begun(node)
        clauses = [node.rescue_clause].compact
        clauses.each { |clause| (after = clause.subsequent) && clauses << after }
        clauses.map { value(_1.statements) }.reduce(value(node.else_clause || node.statements), :|)
      end

      # What the left of an `&&` gives where the right does not run: nil or
      # false, whatever it is.
      # @rbs node: Prism::Node
      #: (Prism::Node) -> Set[Symbol]
      def failing(node)
        before = @asks.dup
        value(node)
      rescue Unread
        @asks = before || Set[]
        Set[:bool, :nil]
      end

      # The next body above: another definition of the name, or the next
      # method_missing, and each of those is read.
      #: () -> Set[Symbol]
      def above
        @asks << @name unless @missing
        Set[]
      end

      # @rbs node: Prism::CallNode
      #: (Prism::CallNode) -> Set[Symbol]
      def called(node)
        arguments = node.arguments&.arguments || []
        return Set[] if node.receiver.nil? && node.name == :raise
        raise Unread if node.safe_navigation?
        return handed if @missing && handed?(node, arguments)
        raise Unread if node.block || arguments.any? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::KeywordHashNode) || _1.is_a?(Prism::ForwardingArgumentsNode) }

        name = node.name.to_s
        raise Unread unless NAMES.fetch(name, nil) == arguments.size

        @asks << name
        Set[]
      end

      #: () -> Set[Symbol]
      def handed
        @asks << @name
        Set[]
      end

      # Whether a method_missing calls the method it was asked for on another
      # object: by its first parameter, which nothing in it writes, or by all
      # of its arguments (`...`).
      # @rbs node: Prism::CallNode
      # @rbs arguments: Array[Prism::Node]
      #: (Prism::CallNode, Array[Prism::Node]) -> bool
      def handed?(node, arguments)
        return false unless node.receiver && SENDS.include?(node.name)

        parameters = @node.parameters
        first = parameters&.requireds&.first
        given = arguments.first
        return given.is_a?(Prism::ForwardingArgumentsNode) if first.nil?
        return false unless first.is_a?(Prism::RequiredParameterNode) && given.is_a?(Prism::LocalVariableReadNode) && given.name == first.name

        !written?(first.name)
      end

      # @rbs name: Symbol
      #: (Symbol) -> bool
      def written?(name)
        nodes = [@node.body].compact #: Array[Prism::Node]
        nodes.any? do |node|
          nodes.concat(node.compact_child_nodes)
          case node
          when Prism::LocalVariableWriteNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode, Prism::LocalVariableTargetNode then node.name == name
          else false
          end
        end
      end
    end
  end
end
