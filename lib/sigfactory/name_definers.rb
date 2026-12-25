# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "library_cache"
require_relative "trees"

module Sigfactory
  # Finds the methods of the libraries that define a method by a name they are
  # handed, as `scope(name, body)` and `store_accessor(store, *keys)` do, and
  # where in the call that name stands. A name from data may be `nil?`, so
  # HandedNames asks where the app's texts hand one on.
  #
  # Runs inside the app, over the Ruby files of its libraries, loaded or not.
  # It follows a parameter through locals, blocks, instance variables, strings
  # and calls, to a definer of Ruby's own. A call goes on to the methods of
  # that name in the same library and to those of Ruby's own classes, so a
  # name that one library hands to another by an object is not followed. It
  # knows Prism and nothing of Rails.
  class NameDefiners
    # The definers of Ruby's own, with the arguments that are names.
    DEFINERS = {
      "define_method" => %w[0], "define_singleton_method" => %w[0], "alias_method" => %w[0], "attr" => %w[0+], "attr_reader" => %w[0+], "attr_writer" => %w[0+], "attr_accessor" => %w[0+]
    }.freeze #: Hash[String, Array[String]]
    # The ones that a class of Ruby's written in C answers.
    BUILT_IN = { "Struct.new" => %w[0+], "Data.define" => %w[0+] }.freeze #: Hash[String, Array[String]]
    EVALS = %w[class_eval instance_eval module_eval].freeze #: Array[String]
    # What Active Model gives a block that writes code to run later.
    WRITTEN = "define_cached_method" #: String
    SENDS = %w[__send__ public_send send].freeze #: Array[String]
    # The classes and modules whose methods every library calls on its own.
    CORE = %w[Class Kernel Module Object].freeze #: Array[String]
    # The gems that share their methods as one library does.
    RAILS = /\A(?:action|active|railties)/ #: Regexp
    # What a call gives that is no part of its receiver or of its arguments.
    APART = /\A(?:class|hash|size|length|count|arity|owner|object_id|inspect|\W.*|\w+\?)\z/ #: Regexp
    KEPT = %w[[] + %].freeze #: Array[String]
    # How many methods of one name a call with no known receiver may reach.
    MANY = 3 #: Integer
    # A definition in a text of code.
    MAKES = /(?:\bdef\s+(?:self\.)?|\balias(?:_method)?\s+:?|\battr_\w+\s+:?|\bdefine_method\s*\(?\s*:?)([^\s(;,]+)/ #: Regexp
    # A module that a library mixes into a class or an object.
    EXTENDS = /\bextend[ (]+(?:::)?([A-Z][\w:]*)/n #: Regexp
    MARK = "\u0001" #: String

    # A call that hands on what the parameters hold: at is where it stands in
    # the call, and from the parameters. A name with an owner in it is that of
    # an instance variable, and whole says that the argument is the keywords as
    # a whole, which a def with keywords takes one by one.
    Flow = Data.define(
      :name, #: String
      :at, #: String?
      :from, #: Set[String]
      :receiver, #: String?
      :whole #: bool
    )

    # A def of a library, or an alias of one, with what it hands on.
    Method = Data.define(
      :owner, #: String
      :name, #: String
      :singleton, #: bool
      :library, #: String
      :flows, #: Array[Flow]
      :original, #: String?
      :keywords #: bool
    )

    # A method that defines one by a name it is handed, with what says which
    # calls may reach it: kind is `singleton` for a method of the owner itself,
    # `class` for one of its objects, and `module` for one of whatever mixes
    # the owner in. within says whether an object of a class of the app does,
    # and extended whether some class or module does.
    Definer = Data.define(
      :owner, #: String
      :name, #: String
      :kind, #: String
      :hidden, #: bool
      :keywords, #: bool
      :within, #: bool
      :extended, #: bool
      :places #: Array[String]
    )

    # A def that names no such method so far.
    Waiting = Data.define(
      :node, #: Prism::DefNode
      :owner, #: String
      :singleton, #: bool
      :library #: String
    )

    # A definer as the texts alone show it, before the process says which
    # modules it mixes in: mixed says that a text extends something with it.
    Shown = Data.define(
      :owner, #: String
      :name, #: String
      :kind, #: String
      :hidden, #: bool
      :keywords, #: bool
      :mixed, #: bool
      :places #: Array[String]
    )

    # @rbs @cache: LibraryCache
    # @rbs @files: Array[String]
    # @rbs @asked: Array[String]
    # @rbs @library: ^(String) -> String
    # @rbs @methods: Array[Method]
    # @rbs @waiting: Hash[String, Array[Waiting]]
    # @rbs @above: Hash[[String, String], String]
    # @rbs @owned: Hash[[String, String], Array[Method]]
    # @rbs @lasts: Hash[[String, String, String], Array[Method]]
    # @rbs @inside: Hash[[String, String], Array[Method]]
    # @rbs @classes: Set[String]
    # @rbs @hidden: Set[[String, String]]
    # @rbs @held: Set[[String, String]]
    # @rbs @functions: Set[[String, String]]
    # @rbs @extended: Set[String]

    # @rbs files: Array[String]
    # @rbs asked: Array[String]
    # @rbs cache: LibraryCache
    # @rbs &library: (String) -> String
    #: (Array[String], Array[String], ?cache: LibraryCache) { (String) -> String } -> void
    def initialize(files, asked, cache: LibraryCache.new, &library)
      @cache = cache
      @files = files
      @asked = asked
      @library = library
      @methods = [] #: Array[Method]
      @waiting = {} #: Hash[String, Array[Waiting]]
      @above = {} #: Hash[[String, String], String]
      @owned = {} #: Hash[[String, String], Array[Method]]
      @lasts = {} #: Hash[[String, String, String], Array[Method]]
      @inside = {} #: Hash[[String, String], Array[Method]]
      @classes = Set.new #: Set[String]
      @hidden = Set.new #: Set[[String, String]]
      @held = Set.new #: Set[[String, String]]
      @functions = Set.new #: Set[[String, String]]
      @extended = Set.new #: Set[String]
    end

    # Each such method with the places of a name in its calls: `0` for the
    # first argument, `1+` for each from the second on, `key:` for a keyword,
    # and `**` for the names of the other keywords. within and extended are the
    # names of the modules that the process mixes into the objects of the
    # app's classes and into classes and modules.
    # @rbs within: Set[String]
    # @rbs extended: Set[String]
    #: (Set[String], Set[String]) -> Array[Definer]
    def definers(within, extended)
      texts = {} #: Hash[String, Hash[String, String]]
      @files.each { |file| (texts[library(file)] ||= {})[file] = File.binread(file) if File.file?(file) }
      made = shown(texts).map do |each|
        Definer.new(owner: each.owner, name: each.name, kind: each.kind, hidden: each.hidden, keywords: each.keywords, within: within.include?(each.owner), extended: each.mixed || extended.include?(each.owner), places: each.places)
      end
      made += BUILT_IN.map do |full, places|
        owner, _, name = full.partition(".")
        Definer.new(owner: owner, name: name, kind: "singleton", hidden: false, keywords: false, within: false, extended: false, places: places)
      end
      made.sort_by { [_1.name, _1.owner, _1.kind] }
    end

    # Whether the argument of a call that stands at given is one of those
    # that a method takes at taken.
    # @rbs taken: String
    # @rbs given: String
    #: (String, String) -> bool
    def self.meets?(taken, given)
      return true if taken == given
      return given.end_with?(":") if taken == "**"
      return taken.end_with?(":") if given == "**"
      return false unless taken.match?(/\A\d/) && given.match?(/\A\d/)

      (taken.end_with?("+") && given.to_i >= taken.to_i) || (given.end_with?("+") && (taken.end_with?("+") || taken.to_i >= given.to_i))
    end

    # Whether a string with the parts may be one of the names, where nil
    # stands for a value that is not known.
    # @rbs parts: Array[String?]
    # @rbs names: Array[String]
    #: (Array[String?], Array[String]) -> bool
    def self.fits?(parts, names)
      pattern = /\A#{parts.map { _1 ? Regexp.escape(_1) : ".*" }.join}\z/m
      names.any? { _1.match?(pattern) }
    rescue ArgumentError, RegexpError
      true
    end

    private

    # The definers of the texts, by the library of each: read again only
    # where a text, its library, or an asked name is another one than the last
    # boot's. No path is part of the answer.
    # @rbs texts: Hash[String, Hash[String, String]]
    #: (Hash[String, Hash[String, String]]) -> Array[Shown]
    def shown(texts)
      key = LibraryCache.key(__FILE__)
      LibraryCache.add(key, @asked.sort.join("\n"))
      texts.each do |library, files|
        LibraryCache.add(key, "#{library} #{files.size}")
        files.each_value { LibraryCache.add(key, _1) }
      end
      kept = @cache.read("name_definers", key.hexdigest)
      return kept.map { |owner, name, kind, hidden, keywords, mixed, places| Shown.new(owner:, name:, kind:, hidden:, keywords:, mixed:, places:) } if kept

      read(texts).tap { |found| @cache.write("name_definers", key.hexdigest, found.map { |each| [each.owner, each.name, each.kind, each.hidden, each.keywords, each.mixed, each.places] }) }
    end

    # @rbs texts: Hash[String, Hash[String, String]]
    #: (Hash[String, Hash[String, String]]) -> Array[Shown]
    def read(texts)
      # A bare name may be another library's module of that name.
      texts.each { |library, files| files.each_value { |text| text.b.scan(EXTENDS) { |(name)| @extended << (name.to_s.include?("::") ? name.to_s : "#{library} #{name}") } } }
      seeds = [*DEFINERS.keys, *BUILT_IN.keys, *EVALS, WRITTEN]
      words = texts.keys.to_h { [_1, seeds] } #: Hash[String, Array[String]]
      known = texts.keys.to_h { [_1, seeds.to_set] } #: Hash[String, Set[String]]
      found = {} #: Hash[Method, Set[String]]
      until words.empty?
        words.each { |library, names| open(library, texts.fetch(library), names) }
        @owned = @methods.group_by { [_1.name, _1.owner] }
        @lasts = @methods.group_by { [_1.name, last(_1.owner), _1.library] }
        @inside = @methods.group_by { [_1.name, _1.library] }
        found = reached
        words = {}
        found.each_key do |method|
          name = method.name == "initialize" ? last(method.owner) : method.name
          (CORE.include?(method.owner) ? texts.keys : [method.library]).each { |library| (words[library] ||= []) << name if !name.empty? && known.fetch(library).add?(name) }
        end
        @held.each { |library, name| (words[library] ||= []) << name if known.fetch(library).add?(name) }
      end
      found.group_by { |method, _| [method.owner, method.name] }.flat_map { |_, each| each.group_by { |method, _| method.singleton }.values }.filter_map do |each|
        method = each.fetch(0).fetch(0)
        owner = method.owner
        name = method.name
        next if DEFINERS.key?(name)

        last = last(owner)
        kind = if name == "initialize" || method.singleton then "singleton"
               elsif @functions.include?([owner, name]) then "singleton"
               elsif CORE.include?(owner) then "core"
               else @classes.include?(owner) ? "class" : "module"
               end
        # An app may give String another ==, whose answer is no true or false.
        Shown.new(owner: owner, name: name == "initialize" ? "new" : name, kind: kind, hidden: @hidden.include?([owner, name]), keywords: each.all? { |method, _| method.keywords },
                  mixed: last.eql?("ClassMethods") || @extended.include?(owner) || each.any? { |method, _| @extended.include?("#{method.library} #{last}") }, places: each.flat_map { |_, places| places.to_a }.uniq.sort)
      end
    end

    # The last part of a constant's name.
    # @rbs owner: String
    #: (String) -> String
    def last(owner) = owner.split("::").last.to_s

    # Each method that hands a parameter to a definer, with the parameters.
    #: () -> Hash[Method, Set[String]]
    def reached
      found = {} #: Hash[Method, Set[String]]
      found.compare_by_identity
      held = Set.new #: Set[String]
      calls = {} #: Hash[String, Array[[Method, Flow]]]
      work = [] #: Array[[Method, String]]
      @methods.each do |method|
        method.flows.each do |flow|
          defines?(method, flow) ? flow.from.each { work << [method, _1] } : (calls[flow.name] ||= []) << [method, flow]
        end
      end
      aliases = @methods.select(&:original).group_by(&:original)
      until work.empty?
        method, place = work.shift || break
        if place.include?("@")
          @held << [method.library, place[/@.*/].to_s]
          calls.fetch(place, []).each { |writer, flow| flow.from.each { work << [writer, _1] } } if held.add?(place)
          next
        end
        next unless (found[method] ||= Set.new).add?(place)

        aliases.fetch(method.name, []).each { work << [_1, place] if _1.owner == method.owner }
        calls.fetch(method.name == "initialize" ? "new" : method.name, []).each do |caller, flow|
          next if flow.whole && method.keywords
          next unless (at = flow.at) && NameDefiners.meets?(place, at) && targets(caller, flow).any? { _1.equal?(method) }

          # The options that are handed on whole hold the ones that are read.
          (flow.from == Set["**"] ? [place.end_with?(":") ? place : "**"] : flow.from).each { work << [caller, _1] }
        end
      end
      found
    end

    # Whether a call is one of a definer of Ruby's own that takes a name there.
    # @rbs method: Method
    # @rbs flow: Flow
    #: (Method, Flow) -> bool
    def defines?(method, flow)
      return true if flow.name.empty?

      at = flow.at or return false
      places = BUILT_IN["#{flow.receiver.to_s.delete_prefix("::")}.#{flow.name}"]
      places ||= DEFINERS[flow.name] unless flow.name == "attr" && flow.receiver
      return false if places.nil? || @owned.key?([flow.name, method.owner])

      places.any? { NameDefiners.meets?(_1, at) }
    end

    # The methods that a call in a method may reach.
    # @rbs method: Method
    # @rbs flow: Flow
    #: (Method, Flow) -> Array[Method]
    def targets(method, flow)
      receiver = flow.receiver
      if flow.name == "new"
        last = %w[self class].include?(receiver.to_s) ? last(method.owner) : receiver.to_s.split("::").last
        return @lasts.fetch(["initialize", last.to_s, method.library], [])
      end
      if receiver.nil? || receiver == "self"
        own = @owned.fetch([flow.name, method.owner], [])
        return own if own.any?
      elsif receiver.match?(/\A(?:::)?[A-Z][\w:]*\z/)
        last = receiver.split("::").last
        own = [] #: Array[Method]
        name = last.to_s
        # A class answers what the ones above it do.
        8.times do
          own = @lasts.fetch([flow.name, name, method.library], []).select(&:singleton)
          break if own.any? || (name = @above.fetch([name, method.library], nil).to_s).empty?
        end
        return own if own.any?
      end
      inside = @inside.fetch([flow.name, method.library], [])
      inside = inside.select(&:singleton) if last
      return inside if inside.any? && inside.size <= (receiver.nil? || receiver == "self" || last ? MANY * 3 : MANY)

      CORE.flat_map { @owned.fetch([flow.name, _1], []) }
    end

    # Reads what may call one of the names in a library: its files that were
    # not read yet, and the defs that wait.
    # @rbs library: String
    # @rbs texts: Hash[String, String]
    # @rbs names: Array[String]
    #: (String, Hash[String, String], Array[String]) -> void
    def open(library, texts, names)
      # `attr_reader :size` hands on no parameter, and most files hold one.
      pattern = /(?<![\w@])(?:#{Regexp.union(names).source})(?!\w|\s*\(?\s*:\w)/n
      # Most texts hold none of the names, and a plain search says so several
      # times faster than the pattern does.
      plain = names.map(&:b)
      texts.select { |_, text| plain.any? { text.include?(_1) } && text.match?(pattern) }.each do |file, text|
        texts.delete(file)
        result = Trees.parse(text)
        walk(result.value, [], false, library) if result.success?
      end
      waiting = @waiting.fetch(library, [])
      @waiting[library] = waiting.reject { |each| (text = each.node.slice.b) && plain.any? { text.include?(_1) } && text.match?(pattern) && hands(each) }
    end

    # @rbs file: String
    #: (String) -> String
    def library(file)
      name = @library.call(file)
      name.match?(RAILS) ? "rails" : name
    end

    # @rbs each: Waiting
    #: (Waiting) -> Array[Method]
    def hands(each)
      @methods << Method.new(owner: each.owner, name: each.node.name.to_s, singleton: each.singleton, library: each.library, flows: Reader.new(each.node, each.owner, @asked).flows, original: nil, keywords: keywords?(each.node))
    end

    # @rbs node: Prism::Node
    # @rbs owner: Array[String]
    # @rbs singleton: bool
    # @rbs library: String
    #: (Prism::Node, Array[String], bool, String) -> void
    def walk(node, owner, singleton, library)
      case node
      when Prism::ClassNode, Prism::ModuleNode
        owner += node.constant_path.slice.split("::").reject(&:empty?)
        above = node.superclass&.slice if node.is_a?(Prism::ClassNode)
        @above[[owner.last.to_s, library]] ||= above.split("::").last.to_s if above&.match?(/\A[\w:]+\z/)
        singleton = false
        @classes << owner.join("::") if node.is_a?(Prism::ClassNode)
        hide(node.body, owner.join("::"))
      when Prism::SingletonClassNode then singleton = true
      when Prism::AliasMethodNode then aliased(node.new_name, node.old_name, owner, singleton, library)
      when Prism::CallNode
        given = node.arguments&.arguments || []
        aliased(given.fetch(0), given.fetch(1), owner, singleton, library) if node.name == :alias_method && given.size == 2
      when Prism::DefNode
        name = owner.empty? ? "Object" : owner.join("::")
        (@waiting[library] ||= []) << Waiting.new(node: node, owner: name, singleton: singleton || !node.receiver.nil?, library: library)
      end
      node.compact_child_nodes.each { walk(_1, owner, singleton, library) }
    end

    # Whether every call of a def takes `key: value` for keywords.
    # @rbs node: Prism::DefNode
    #: (Prism::DefNode) -> bool
    def keywords?(node) = (given = node.parameters) ? given.keywords.any? || given.keyword_rest.is_a?(Prism::KeywordRestParameterNode) : false

    # Notes the methods of a body that only self can call, and the ones that
    # a module answers itself.
    # @rbs body: Prism::Node?
    # @rbs owner: String
    #: (Prism::Node?, String) -> void
    def hide(body, owner)
      return unless body.is_a?(Prism::StatementsNode)

      hidden = nil #: Set[[String, String]]?
      body.body.each do |node|
        case node
        when Prism::DefNode then hidden << [owner, node.name.to_s] if hidden && node.receiver.nil?
        when Prism::CallNode
          next unless node.receiver.nil? && %i[module_function private protected public].include?(node.name)

          given = node.arguments&.arguments || []
          to = { module_function: @functions, private: @hidden, protected: @hidden }.fetch(node.name, nil)
          next hidden = to if given.empty?

          given.each do |each|
            name = each.is_a?(Prism::DefNode) ? each.name.to_s : (each.unescaped if each.is_a?(Prism::SymbolNode) || each.is_a?(Prism::StringNode))
            to ? to << [owner, name.to_s] : @hidden.delete([owner, name.to_s])
          end
        end
      end
    end

    # @rbs new_name: Prism::Node
    # @rbs old_name: Prism::Node
    # @rbs owner: Array[String]
    # @rbs singleton: bool
    # @rbs library: String
    #: (Prism::Node, Prism::Node, Array[String], bool, String) -> void
    def aliased(new_name, old_name, owner, singleton, library)
      return unless (new_name.is_a?(Prism::SymbolNode) || new_name.is_a?(Prism::StringNode)) && (old_name.is_a?(Prism::SymbolNode) || old_name.is_a?(Prism::StringNode))

      @methods << Method.new(owner: owner.empty? ? "Object" : owner.join("::"), name: new_name.unescaped, singleton: singleton, library: library, flows: [], original: old_name.unescaped, keywords: false)
    end

    # What one def hands on of its parameters.
    class Reader
      # The locals that hold the options of a call.
      OPTIONS = /\A(?:opts|options|kwargs)\z/ #: Regexp
      # What reads one option, and what gives the options again.
      READS = %i[[] delete dig extract! fetch].freeze #: Array[Symbol]
      AGAIN = %i[compact dup except merge reverse_merge slice symbolize_keys to_h with_defaults].freeze #: Array[Symbol]

      # @rbs @node: Prism::DefNode
      # @rbs @owner: String
      # @rbs @asked: Array[String]
      # @rbs @held: Hash[Symbol, Set[String]]
      # @rbs @codes: Hash[Symbol, Array[Prism::Node]]
      # @rbs @options: Set[Symbol]

      # @rbs node: Prism::DefNode
      # @rbs owner: String
      # @rbs asked: Array[String]
      #: (Prism::DefNode, String, Array[String]) -> void
      def initialize(node, owner, asked)
        @node = node
        @owner = owner
        @asked = asked
        @held = {} #: Hash[Symbol, Set[String]]
        @codes = {} #: Hash[Symbol, Array[Prism::Node]]
        @options = Set.new #: Set[Symbol]
      end

      #: () -> Array[Flow]
      def flows
        body = @node.body or return []
        take(@node.parameters)
        nodes = inside(body)
        # A block that runs again hands a local that is written further down.
        2.times { nodes.each { write(_1) } }
        nodes.flat_map { flow(_1) }.reject { _1.from.empty? }
      end

      private

      # The nodes of a def in the order of its text, without those of a def
      # in it.
      # @rbs node: Prism::Node
      #: (Prism::Node) -> Array[Prism::Node]
      def inside(node) = node.is_a?(Prism::DefNode) ? [] : [node, *node.compact_child_nodes.flat_map { inside(_1) }]

      # @rbs parameters: Prism::ParametersNode?
      #: (Prism::ParametersNode?) -> void
      def take(parameters)
        return unless parameters

        places = parameters.requireds + parameters.optionals
        places.each_with_index { |each, index| option?(each) || hold(each, Set[index.to_s]) }
        rest = parameters.rest
        hold(rest, Set["#{places.size}+"]) if rest
        parameters.posts.each { hold(_1, Set["#{places.size}+"]) }
        parameters.keywords.each { |each| hold(each, Set["#{each.name}:"]) if each.is_a?(Prism::RequiredKeywordParameterNode) || each.is_a?(Prism::OptionalKeywordParameterNode) }
        last = parameters.keyword_rest
        (name = last.name) && @options << name if last.is_a?(Prism::KeywordRestParameterNode)
      end

      # Whether a parameter takes the options of a call as one hash. What one
      # of them holds is no name because another is.
      # @rbs node: Prism::Node
      #: (Prism::Node) -> bool
      def option?(node)
        name = node.name if node.is_a?(Prism::RequiredParameterNode) || node.is_a?(Prism::OptionalParameterNode)
        return false unless name && (name.match?(OPTIONS) || (node.is_a?(Prism::OptionalParameterNode) && node.value.is_a?(Prism::HashNode)))

        @options << name
        true
      end

      # Whether a value is the options as a whole.
      # @rbs node: Prism::Node?
      #: (Prism::Node?) -> bool
      def options?(node)
        case node
        when Prism::LocalVariableReadNode then @options.include?(node.name)
        when Prism::CallNode then AGAIN.include?(node.name) && options?(node.receiver)
        when Prism::AssocSplatNode then options?(node.value)
        when Prism::KeywordHashNode, Prism::HashNode then node.elements.any? { options?(_1) }
        else false
        end
      end

      # @rbs node: Prism::Node
      # @rbs from: Set[String]
      #: (Prism::Node, Set[String]) -> void
      def hold(node, from)
        case node
        when Prism::MultiTargetNode then node.compact_child_nodes.each { hold(_1, from) }
        when Prism::SplatNode then (inner = node.expression) && hold(inner, from)
        when Prism::LocalVariableTargetNode, Prism::RequiredParameterNode, Prism::OptionalParameterNode, Prism::RestParameterNode, Prism::RequiredKeywordParameterNode, Prism::OptionalKeywordParameterNode,
             Prism::KeywordRestParameterNode
          (name = node.name) && (@held[name] ||= Set.new).merge(from)
        end
      end

      # @rbs node: Prism::Node
      #: (Prism::Node) -> void
      def write(node)
        case node
        when Prism::LocalVariableWriteNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode
          @options << node.name if options?(node.value)
          (@held[node.name] ||= Set.new).merge(from(node.value))
          (@codes[node.name] ||= []) << node.value if node.value.is_a?(Prism::InterpolatedStringNode)
        when Prism::MultiWriteNode then [*node.lefts, node.rest, *node.rights].compact.each { hold(_1, from(node.value)) }
        when Prism::CallNode
          block = node.block
          return unless block.is_a?(Prism::BlockNode)

          given = options?(node.receiver) ? Set["**"] : from(node.receiver)
          case parameters = block.parameters
          when Prism::BlockParametersNode then (parameters.parameters&.requireds || []).each { hold(_1, given) }
          when Prism::NumberedParametersNode, Prism::ItParametersNode then %i[_1 _2 it].each { (@held[_1] ||= Set.new).merge(given) }
          end
        end
      end

      # The parameters that a value may hold a name of.
      # @rbs node: Prism::Node?
      #: (Prism::Node?) -> Set[String]
      def from(node)
        case node
        when Prism::LocalVariableReadNode then @held.fetch(node.name, Set.new)
        when Prism::ItLocalVariableReadNode then @held.fetch(:it, Set.new)
        when Prism::InstanceVariableReadNode then Set["#{@owner}#{node.name}"]
        when Prism::InterpolatedStringNode, Prism::InterpolatedSymbolNode then NameDefiners.fits?(node.parts.map { _1.is_a?(Prism::StringNode) ? _1.unescaped : nil }, @asked) ? all(node) : Set.new
        when Prism::CallNode
          if READS.include?(node.name) && options?(node.receiver)
            key = node.arguments&.arguments&.first
            return Set[key.is_a?(Prism::SymbolNode) || key.is_a?(Prism::StringNode) ? "#{key.unescaped}:" : "**"]
          end

          !KEPT.include?(node.name.to_s) && node.name.match?(APART) ? Set.new : from(node.receiver) | from(node.arguments)
        when Prism::EmbeddedStatementsNode, Prism::StatementsNode, Prism::ParenthesesNode, Prism::ArrayNode, Prism::SplatNode, Prism::HashNode, Prism::KeywordHashNode, Prism::AssocNode, Prism::AssocSplatNode,
             Prism::OrNode, Prism::AndNode, Prism::IfNode, Prism::ElseNode, Prism::UnlessNode, Prism::ArgumentsNode, Prism::CaseNode, Prism::WhenNode
          all(node)
        else Set.new
        end
      end

      # @rbs node: Prism::Node
      #: (Prism::Node) -> Set[String]
      def all(node) = node.compact_child_nodes.reduce(Set.new) { |found, each| found | from(each) } #: Set[String]

      # @rbs node: Prism::Node
      #: (Prism::Node) -> Array[Flow]
      def flow(node)
        case node
        when Prism::InstanceVariableWriteNode, Prism::InstanceVariableOrWriteNode then [Flow.new(name: "#{@owner}#{node.name}", at: nil, from: from(node.value), receiver: nil, whole: false)]
        when Prism::CallNode
          given = node.arguments&.arguments || []
          name = node.name.to_s
          first = given.first
          name, given = first.unescaped, given.drop(1) if SENDS.include?(name) && (first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode))
          return given.first(1).flat_map { code(_1) } if EVALS.include?(name) || name == "<<"

          given.each_with_index.flat_map { |each, index| handed(each, index, name, node.receiver&.slice) }
        else []
        end
      end

      # @rbs node: Prism::Node
      # @rbs index: Integer
      # @rbs name: String
      # @rbs receiver: String?
      #: (Prism::Node, Integer, String, String?) -> Array[Flow]
      def handed(node, index, name, receiver)
        whole = options?(node) ? [Flow.new(name: name, at: "**", from: Set["**"], receiver: receiver, whole: false)] : [] #: Array[Flow]
        return whole + [Flow.new(name: name, at: node.is_a?(Prism::SplatNode) ? "#{index}+" : index.to_s, from: from(node), receiver: receiver, whole: false)] unless node.is_a?(Prism::KeywordHashNode)

        whole + node.elements.map do |each|
          key = each.key if each.is_a?(Prism::AssocNode)
          Flow.new(name: name, at: key.is_a?(Prism::SymbolNode) ? "#{key.unescaped}:" : "**", from: from(each), receiver: receiver, whole: false)
        end + [Flow.new(name: name, at: index.to_s, from: from(node), receiver: receiver, whole: true)]
      end

      # What a text of code defines by a name that stands in it.
      # @rbs node: Prism::Node
      #: (Prism::Node) -> Array[Flow]
      def code(node)
        return @codes.fetch(node.name, []).flat_map { code(_1) } if node.is_a?(Prism::LocalVariableReadNode)
        return code(node.receiver || node) if node.is_a?(Prism::CallNode) && node.receiver.is_a?(Prism::InterpolatedStringNode)
        return [] unless node.is_a?(Prism::InterpolatedStringNode)

        values = [] #: Array[Set[String]]
        parts = node.parts.flat_map { |part| part.is_a?(Prism::InterpolatedStringNode) ? part.parts : [part] }
        text = parts.map do |part|
          next part.unescaped if part.is_a?(Prism::StringNode)

          values << (part.is_a?(Prism::EmbeddedStatementsNode) ? from(part.statements) : Set.new)
          "#{MARK}#{values.size - 1}#{MARK}"
        end.join
        text.scan(MAKES).flat_map do |(made)|
          pieces = made.to_s.split(MARK, -1)
          next [] if pieces.size < 3 || !NameDefiners.fits?(pieces.each_with_index.map { |piece, index| piece if index.even? }, @asked)

          pieces.each_with_index.filter_map { |piece, index| Flow.new(name: "", at: nil, from: values.fetch(piece.to_i), receiver: nil, whole: false) if index.odd? }
        end
      end
    end
  end
end
