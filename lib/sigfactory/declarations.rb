# frozen_string_literal: true
# rbs_inline: enabled

require "digest"
require "json"
require "rbs"
require_relative "cache_file"
require_relative "false_signatures"
require_relative "inputs"
require_relative "doubts/spread_blocks"

module Sigfactory
  # What the signatures outside sig/sigfactory/ already declare, by class or
  # module name: that it is declared, its type parameters, whether a
  # declaration names its superclass or a self type, and each member. What is
  # declared here wins: sigfactory writes none of it. It reads RBS and never
  # Ruby. The app's own signature files are the .rbs files under sig/ outside
  # sig/sigfactory/, and it parses them itself; the library signatures come as
  # the loaders Project builds from the Steepfile, and it reads their files
  # itself too, so that it knows each one it read. It also reads what the
  # app's own files claim, which FalseSignatures holds against the app.
  class Declarations
    # @rbs @namespaces: Array[FalseSignatures::Claims::Namespace]
    # @rbs @constants: Array[FalseSignatures::Claims::Constant]
    # @rbs @methods: Array[FalseSignatures::Claims::Method]
    # @rbs @constructors: Hash[String, Array[[RBS::AST::Members::MethodDefinition, Array[String]?]]]
    # @rbs @written: Array[[String, String, RBS::TypeName, Array[String], FalseSignatures::Place, bool]]
    # @rbs @interface_names: Hash[String, Array[String]]?
    # @rbs @method_names: Set[String]?
    # @rbs @library: Set[String]
    # @rbs @answers: Hash[[String, Symbol, String], bool]?

    # A signature file that does not parse. Writing past it would declare
    # what it may already declare a second time.
    class Invalid < StandardError; end

    # RBS makes these instance methods private unless a member says
    # otherwise, as Ruby does.
    PRIVATE_BY_NAME = %w[initialize initialize_copy initialize_clone initialize_dup respond_to_missing?].freeze #: Array[String]

    # How the cache spells a member's kind.
    # A member is a method of each kind, a constant, a type alias, or a
    # module or an interface the declaration includes or extends, by the
    # name written. A pure one is a reader that the checker takes to give the
    # same value twice: an attribute, or a method annotated so. One that takes
    # a block has no overload without one. An aliased one is no member but
    # the name that a class or module alias stands for, as written.
    KINDS = { "instance" => :instance, "singleton" => :singleton, "constant" => :constant, "type" => :type, "include" => :include, "extend" => :extend,
              "prepend" => :prepend, "variable" => :variable, "returns_self" => :returns_self, "mentions_self" => :mentions_self, "alias" => :alias,
              "overloads" => :overloads, "private" => :private, "number" => :number, "pure" => :pure, "takes_block" => :takes_block, "typed_block" => :typed_block, "aliased" => :aliased }.freeze #: Hash[String, Symbol]

    # The app's own signature files under the app root, in path order.
    # @rbs root: String
    #: (String) -> Array[String]
    def self.app_files(root)
      Dir.glob(Inputs::APP_SIGNATURES, base: root).reject { _1.start_with?(Inputs::OUTPUT) }.sort
    end

    # The generated interfaces that the app's own signature files name, each
    # by its methods, as the file of the interfaces has them now. The name
    # does not say the methods for sure ("_Needs_index" may be `[]` or
    # `index`), so where that file is gone or does not parse, there is none,
    # and the checker says that the name is unknown.
    # @rbs root: String
    #: (String) -> Hash[Array[String], String]
    def self.held_interfaces(root)
      path = File.join(root, Inputs::OUTPUT, Signatures::NEEDS_PATH)
      return {} unless File.file?(path)

      texts = app_files(root).map { Inputs.text(File.join(root, _1)) }
      named = texts.flat_map { _1.scan(/\b#{Interfaces::PREFIX}\w+/) }.to_set(&:to_s)
      # One that the app declares itself is not generated.
      named -= texts.flat_map { _1.scan(/\binterface\s+(?:\S*::)?\K#{Interfaces::PREFIX}\w+/) }.map(&:to_s)
      return {} if named.empty?

      held = {} #: Hash[Array[String], String]
      parse(RBS::Buffer.new(name: Pathname(path), content: Inputs.text(path))).last.each do |outer|
        next unless outer.is_a?(RBS::AST::Declarations::Module)

        outer.members.each do |each|
          next unless each.is_a?(RBS::AST::Declarations::Interface) && named.include?(each.name.name.to_s)

          held[each.members.filter_map { _1.name.to_s if _1.is_a?(RBS::AST::Members::MethodDefinition) }] = each.name.name.to_s
        end
      end
      held
    rescue Invalid
      {}
    end

    # Parses the app's own signature files first, so that one that does not
    # parse stops sigfactory before it reads the libraries. Parsing the library
    # files is most of the time a read takes, so with a cache path the
    # library part comes from the cache when its key still matches. The app's
    # own files are parsed every time: they change between two runs.
    # @rbs root: String
    # @rbs libraries: Array[RBS::EnvironmentLoader]
    # @rbs cache: String?
    # @rbs own: bool -- false reads the libraries alone
    #: (String, Array[RBS::EnvironmentLoader], ?cache: String?, ?own: bool) -> Declarations
    def self.read(root, libraries, cache: nil, own: true)
      declarations = new
      files = own ? app_files(root) : [] #: Array[String]
      files.each do |path|
        buffer = RBS::Buffer.new(name: Pathname(path), content: Inputs.text(File.join(root, path)))
        directives, decls = parse(buffer)
        declarations.add(decls, app: true, directives: !directives.empty?)
      end
      declarations.held_interfaces = held_interfaces(root)
      declarations.absorb(library(libraries, cache))
    end

    # The interfaces that Signatures writes whatever the parameters ask for.
    attr_accessor :held_interfaces #: Hash[Array[String], String]

    # What the library files declare, from the cache when the files are the
    # ones it was written from.
    # @rbs libraries: Array[RBS::EnvironmentLoader]
    # @rbs cache: String?
    #: (Array[RBS::EnvironmentLoader], String?) -> Hash[String, Hash[Symbol, untyped]]
    def self.library(libraries, cache)
      files = library_files(libraries)
      key = key_of(files)
      cached = cache && cached(cache, key)
      return cached if cached

      library = new
      files.each { |path, content| library.add(parse(RBS::Buffer.new(name: path, content: content)).last) }
      store(cache, key, library.entries) if cache
      library.entries
    end

    # Each library file with its text, in the order each loader's own
    # each_signature reads them: by directory, then by path, each file once
    # per loader. Reading them here rather than through each_signature is
    # what lets the cache key name every file a read depends on.
    # @rbs libraries: Array[RBS::EnvironmentLoader]
    #: (Array[RBS::EnvironmentLoader]) -> Array[[Pathname, String]]
    def self.library_files(libraries)
      libraries.flat_map do |loader|
        files = [] #: Array[[Pathname, String]]
        each_library_file(loader) { |_, path, text| files << [path, text] }
        files
      end
    end

    #: (RBS::EnvironmentLoader) { (RBS::EnvironmentLoader::source, Pathname, String) -> void } -> void
    def self.each_library_file(loader)
      seen = Set.new #: Set[Pathname]
      loader.each_dir do |source, dir|
        RBS::FileFinder.each_file(dir, skip_hidden: !source.is_a?(Pathname)) do |path|
          yield source, path, path.read(encoding: "UTF-8") if seen.add?(path)
        end
      end
    end

    # Everything that decides what the library files declare: each file by
    # path and text, in the order they are read; the version of the parser
    # that reads them; and this file, whose code turns them into entries. A
    # change to the collection lock, the Steepfile, or an installed gem's
    # signatures changes the files the loaders find, so it changes the key.
    # @rbs files: Array[[Pathname, String]]
    #: (Array[[Pathname, String]]) -> String
    def self.key_of(files)
      digest = Digest::SHA256.new
      digest << "rbs #{RBS::VERSION}\0#{Digest::SHA256.file(__FILE__).hexdigest}\n"
      files.each { |path, content| digest << "#{path}\0#{Digest::SHA256.hexdigest(content)}\n" }
      digest.hexdigest
    end

    # The cached entries, or nil when there are none for this key. A file
    # that does not parse or has the wrong shape is a miss, not an error:
    # the libraries are read again and the file is written over.
    # @rbs path: String
    # @rbs key: String
    #: (String, String) -> Hash[String, Hash[Symbol, untyped]]?
    def self.cached(path, key)
      data = CacheFile.read(path)
      return unless data.is_a?(Hash) && data["key"] == key && data["entries"].is_a?(Hash)

      entries = {} #: Hash[String, Hash[Symbol, untyped]]
      data["entries"].each do |name, entry|
        revived = revive(entry) or return nil
        entries[name] = revived
      end
      entries
    end

    # One entry as the cache keeps it, or nil when it is not one.
    # @rbs entry: untyped
    #: (untyped) -> Hash[Symbol, untyped]?
    def self.revive(entry)
      return unless entry.is_a?(Hash)

      params, superclass, self_type, aliased, members = entry.values_at("type_params", "superclass", "self_type", "alias", "members")
      mod = entry["module"]
      return unless params.is_a?(Array) && params.all?(String) && [superclass, self_type, aliased, mod].all? { [true, false].include?(_1) }
      return unless members.is_a?(Array) && members.all? { _1.is_a?(Array) && _1.size == 2 && KINDS.key?(_1[0]) && _1[1].is_a?(String) }

      { type_params: params, superclass: superclass, self_type: self_type, alias: aliased, module: mod,
        members: Set.new(members.map { [KINDS.fetch(_1), _2] }) }
    end

    # @rbs path: String
    # @rbs key: String
    # @rbs entries: Hash[String, Hash[Symbol, untyped]]
    #: (String, String, Hash[String, Hash[Symbol, untyped]]) -> void
    def self.store(path, key, entries)
      CacheFile.write(path, { key: key, entries: entries.transform_values { |entry| entry.merge(members: entry[:members].to_a) } })
    end

    # A text with a type that gives a block another self, as `[self: Other]`.
    OTHER_SELF = /\[\s*self\s*:/ #: Regexp

    # The methods that some text declares with a block, or a proc, that runs
    # on another self, by name: the caller knows no more of a call than its
    # name. An alias of one counts, in whatever text it stands.
    # @rbs texts: Array[String]
    #: (Array[String]) -> Set[Symbol]
    def self.other_selves(texts)
      names = Set.new #: Set[Symbol]
      texts.each do |text|
        next unless text.match?(OTHER_SELF)

        queue = kept(UNNAMED, text) #: Array[untyped]
        while (row = queue.shift)
          queue.concat(row.members) if row.respond_to?(:members)
          names << row.name if row.is_a?(RBS::AST::Members::MethodDefinition) && row.overloads.any? { other_self?(_1.method_type) }
        end
      end
      with_aliases(names, texts)
    end

    # The names with those that some text declares as an alias of one.
    # @rbs names: Set[Symbol]
    # @rbs texts: Array[String]
    #: (Set[Symbol], Array[String]) -> Set[Symbol]
    def self.with_aliases(names, texts)
      return names if names.empty?

      pairs = texts.flat_map { _1.scan(/^\s*alias\s+(?:self\.)?`?([^\s`]+)`?\s+(?:self\.)?`?([^\s`]+)`?/) }.map { |pair| Array(pair).map { _1.to_s.to_sym } }
      nil while pairs.reject! { |pair| names.include?(pair.last) && names.add(pair.first) }
      names
    end

    # A text with a method that never returns.
    STOPPING = /->\s*bot\b/ #: Regexp

    # The methods that some text declares never to return, by name.
    # @rbs texts: Array[String]
    #: (Array[String]) -> Set[Symbol]
    def self.stopping(texts)
      names = Set.new #: Set[Symbol]
      texts.each do |text|
        next unless text.match?(STOPPING)

        queue = kept(UNNAMED, text) #: Array[untyped]
        while (row = queue.shift)
          queue.concat(row.members) if row.respond_to?(:members)
          names << row.name if row.is_a?(RBS::AST::Members::MethodDefinition) && row.overloads.any? { _1.method_type.type.return_type.is_a?(RBS::Types::Bases::Bottom) }
        end
      end
      with_aliases(names, texts)
    end

    # A text with a block that may be handed an Array or something else.
    MIXED_BLOCK = /\{\s*\([^{}]*\[[^{}]*\][^{}]*[|?]|\{\s*\([^{}]*[|?][^{}]*\[/ #: Regexp

    # The methods that some text declares with a block that is handed an
    # Array or something else, as `String#scan` hands one, by name.
    # @rbs texts: Array[String]
    #: (Array[String]) -> Set[Symbol]
    def self.mixed_blocks(texts)
      texts.each_with_object(Set.new) do |text, names|
        next unless text.match?(MIXED_BLOCK)

        queue = kept(UNNAMED, text) #: Array[untyped]
        while (row = queue.shift)
          queue.concat(row.members) if row.respond_to?(:members)
          next unless row.is_a?(RBS::AST::Members::MethodDefinition)

          names << row.name if row.overloads.any? { |each| (block = each.method_type.block) && [*block.type.each_param].any? { SpreadBlocks.mixed?(_1.type) } }
        end
      end
    end

    # A type that is a list, a hash, a set, a tuple, or a record whose
    # elements have a type, and one that holds another.
    LISTED = /(?<!\w)(?:Array|Hash|Set)\[(?!untyped(?:, untyped)*\])|(?<!\w)(?:\[(?!\])|\{ )/ #: Regexp
    LISTS = /[\[{].*(?:#{LISTED})/ #: Regexp

    # The methods whose type in some text gives a collection, by name, each
    # with whether that one may hold another, and by their full names, as the
    # checker writes what a call reached. A name that says nothing of its
    # elements, as an alias and a class below Array do, counts as one of both.
    # @rbs texts: Array[String]
    #: (Array[String]) -> [Hash[Symbol, bool], Set[String]]
    def self.listing(texts)
      names = {} #: Hash[Symbol, bool]
      full = Set.new #: Set[String]
      queue = texts.flat_map { |text| kept(UNNAMED, text).map { ["", _1] } } #: Array[[String, untyped]]
      members = [] #: Array[[String, untyped]]
      below = Set.new(%w[number Array Hash Set]) #: Set[String]
      aliases = Set.new #: Set[String]
      above = [] #: Array[[String, String]]
      queue.each do |owner, row|
        case row
        when RBS::AST::Declarations::Class, RBS::AST::Declarations::Module, RBS::AST::Declarations::Interface
          name = row.name.absolute? ? row.name.to_s : "#{owner}::#{row.name}"
          row.members.each { queue << [name, _1] }
          above << [row.name.name.to_s, row.super_class.name.name.to_s] if row.is_a?(RBS::AST::Declarations::Class) && row.super_class
        when RBS::AST::Declarations::TypeAlias then aliases << row.name.name.to_s
        when RBS::AST::Members::MethodDefinition, RBS::AST::Members::AttrReader, RBS::AST::Members::AttrAccessor then members << [owner, row]
        end
      end
      nil while above.reject! { |name, over| below.include?(over) && below.add(name) }
      unsaid = /(?<!\w)(?:#{Regexp.union([*(below - %w[Array Hash Set]), *aliases].sort)})(?!\w)/
      members.each do |owner, row|
        given = row.is_a?(RBS::AST::Members::MethodDefinition) ? row.overloads.map { _1.method_type.type.return_type.to_s } : [row.type.to_s]
        hidden = given.any? { _1.match?(unsaid) }
        next unless hidden || given.any? { _1.match?(LISTED) }

        names[row.name] = names.fetch(row.name, false) || hidden || given.any? { _1.match?(LISTS) }
        full << "#{owner}##{row.name}" unless row.kind == :singleton
        full << "#{owner}.#{row.name}" unless row.kind == :instance
      end
      [names, full]
    end

    # The methods that some text declares with type parameters of their own,
    # or with a result that may be nil though its type does not say so: by
    # name, the classes and modules that do, written `singleton(::IO)` for a
    # method of the class itself. What a call of one gives does not stand in
    # its type alone. An alias of a name that its own class does not declare
    # may be of any other's.
    # @rbs texts: Array[String]
    #: (Array[String]) -> Hash[String, Set[String]]
    def self.unsaid(texts)
      found = {} #: Hash[String, Set[String]]
      declared = Set.new #: Set[[String, String]]
      aliases = [] #: Array[[String, String, String]]
      texts.each do |text|
        next unless text.match?(/\[[^\]]*\]\s*[({]|implicitly-returns-nil|\balias\b/)

        queue = kept(UNNAMED, text).map { [_1, ""] } #: Array[[untyped, String]]
        while (pair = queue.shift)
          row, space = pair
          if row.respond_to?(:members)
            inner = row.name.absolute? ? row.name.to_s : "#{space}::#{row.name}"
            queue.concat(row.members.map { [_1, inner] })
          elsif row.is_a?(RBS::AST::Members::MethodDefinition)
            sides = row.kind == :singleton_instance ? %i[instance singleton] : [row.kind] #: Array[Symbol]
            owners = sides.map { _1 == :singleton ? "singleton(#{space})" : space }
            owners.each { declared << [_1, row.name.to_s] }
            next unless row.overloads.any? { !_1.method_type.type_params.empty? } || [row, *row.overloads].any? { |each| each.annotations.any? { _1.string == "implicitly-returns-nil" } }

            (found[row.name.to_s] ||= Set.new).merge(owners)
          elsif row.is_a?(RBS::AST::Members::Alias)
            aliases << [row.kind == :singleton ? "singleton(#{space})" : space, row.new_name.to_s, row.old_name.to_s]
          end
        end
      end
      aliases.each { |owner, name, _| declared << [owner, name] }
      nil while aliases.reject! do |owner, name, old|
        from = found.fetch(old, Set.new) #: Set[String]
        next false unless declared.include?([owner, old]) ? from.include?(owner) : from.any?

        (found[name] ||= Set.new) << owner
      end
      found
    end

    # Whether each method of the name that a text declares gives a String.
    # @rbs texts: Array[String]
    # @rbs name: Symbol
    #: (Array[String], Symbol) -> bool
    def self.text?(texts, name)
      texts.select { _1.match?(/\b#{name}\b/) }.all? do |text|
        queue = kept(UNNAMED, text) #: Array[untyped]
        queue.each do |row|
          queue.concat(row.members) if row.respond_to?(:members)
        end
        queue.none? do |row|
          case row
          when RBS::AST::Members::MethodDefinition then row.name == name && row.overloads.any? { !_1.method_type.type.return_type.to_s.match?(/\A(?:(?:::)?String|"[^"]*"|untyped)\z/) }
          when RBS::AST::Members::AttrReader, RBS::AST::Members::AttrAccessor then row.name == name
          end
        end
      end
    end

    # Whether a type, or one in it, has a self of its own.
    # @rbs type: untyped -- a method type, or a type
    #: (untyped) -> bool
    def self.other_self?(type)
      return true if type.is_a?(RBS::Types::Proc) && type.self_type
      return true if (type.is_a?(RBS::Types::Proc) || type.is_a?(RBS::MethodType)) && type.block&.self_type

      type.each_type.any? { other_self?(_1) }
    end
    private_class_method :other_self?

    # The file's directives, such as `use`, and its declarations.
    # @rbs buffer: RBS::Buffer
    #: (RBS::Buffer) -> [Array[RBS::AST::Directives::t], Array[RBS::AST::Declarations::t]]
    def self.parse(buffer)
      _, directives, decls = RBS::Parser.parse_signature(buffer)
      [directives, decls]
    rescue RBS::BaseError => e
      raise Invalid, "#{buffer.name} does not parse: #{e.message}"
    end

    # @rbs!
    #   self.@kept: Hash[String, Array[RBS::AST::Declarations::t]]?
    #   self.@latest: Hash[String, String]?

    # How many texts `kept` holds: twice what the rounds of a small app ask
    # about, so a run finds each again and a long process does not grow.
    KEPT = 2_000 #: Integer

    # The name of a text whose file the caller does not say.
    UNNAMED = "signatures" #: String
    private_constant :KEPT, :UNNAMED

    # The declarations of a text, parsed once however many readers ask and
    # under whatever name. The rounds ask several questions, one after the
    # other, of the same signatures, and most of these change in no round.
    # Where a file has a new text, the one before goes: a model's file is
    # large, and its declarations are many times as large as the text. The
    # text that nobody asked about for the longest time goes too, once there
    # are KEPT.
    #
    # A place in a declaration names the file that asked first, so a caller
    # that needs places parses the file itself. The list is the caller's own,
    # which some empty as they read it. The declarations in it are
    # everyone's, and nothing changes one.
    # @rbs name: String
    # @rbs text: String
    #: (String, String) -> Array[RBS::AST::Declarations::t]
    def self.kept(name, text)
      kept = @kept ||= {} #: Hash[String, Array[RBS::AST::Declarations::t]]
      latest = @latest ||= {} #: Hash[String, String]
      found = kept.delete(text) || parse(RBS::Buffer.new(name: Pathname(name), content: text)).last
      before = latest[name] unless name == UNNAMED
      kept.delete(before) if before && before != text
      latest[name] = text
      kept[text] = found
      kept.shift if kept.size > KEPT
      found.dup
    end

    # Each class or module as all of its declarations together say: its
    # type parameters, whether one names a superclass or a self type,
    # whether it is an alias, and its members.
    def initialize #: void
      @optional_variables = [] #: Array[[String, String, String]]
      @entries = {} #: Hash[String, Hash[Symbol, untyped]]
      @library = Set.new #: Set[String]
      @held_interfaces = {}
      @namespaces = [] #: Array[FalseSignatures::Claims::Namespace]
      @constants = [] #: Array[FalseSignatures::Claims::Constant]
      @methods = [] #: Array[FalseSignatures::Claims::Method]
      # Each signature that the app's files write for a class's own new, with
      # the declarations around it, nil in a file with directives.
      @constructors = {}
      # A superclass or a mixin as written, with the class or module it is
      # written in, how, the declarations around it, its place, and whether
      # its file has directives.
      @written = [] #: Array[[String, String, RBS::TypeName, Array[String], FalseSignatures::Place, bool]]
    end

    # Explicit optional instance variables for checking guarded reads.
    attr_reader :optional_variables #: Array[[String, String, String]]

    # Each class or module by name: its type parameters, whether a
    # declaration names its superclass or a self type, and its members.
    attr_reader :entries #: Hash[String, Hash[Symbol, untyped]]

    # Two reads that declare the same things are equal, whichever way each
    # read the library files.
    # @rbs other: untyped
    #: (untyped) -> bool
    def ==(other) = other.is_a?(Declarations) && entries == other.entries && claims == other.claims

    # Adds the entries of a later read, as if its declarations came after
    # these: a later list of type parameters wins, and the rest add up.
    # @rbs others: Hash[String, Hash[Symbol, untyped]]
    #: (Hash[String, Hash[Symbol, untyped]]) -> self
    def absorb(others)
      @method_names = nil
      @interface_names = nil
      @answers = nil
      @library.merge(others.keys)
      others.each do |name, other|
        params = [] #: Array[String]
        entry = @entries[name] ||= { type_params: params, superclass: false, self_type: false, alias: false, module: false, members: Set.new }
        entry[:type_params] = other[:type_params] unless other[:type_params].empty?
        entry[:superclass] ||= other[:superclass]
        entry[:module] ||= other[:module]
        entry[:self_type] ||= other[:self_type]
        entry[:alias] ||= other[:alias]
        entry[:members] = entry[:members] | other[:members]
      end
      self
    end

    # app says the declarations come from the app's own signature files,
    # and directives that their file has directives, such as `use`, which
    # change what a written name means there.
    # @rbs decls: Array[RBS::AST::Declarations::t]
    # @rbs app: bool
    # @rbs directives: bool
    #: (Array[RBS::AST::Declarations::t], ?app: bool, ?directives: bool) -> self
    def add(decls, app: false, directives: false)
      @method_names = nil
      @interface_names = nil
      @answers = nil
      decls.each { walk(_1, RBS::Namespace.root) }
      return self unless app

      decls.each { claim(_1, RBS::Namespace.root, [], directives) }
      self
    end

    # What the app's own signature files claim. A superclass or a mixin is
    # claimed by the absolute name RBS gives the written one: the first of
    # the declarations around it, innermost first, then the top, that
    # declares the head of the name, as RBS resolves a name. known says
    # what other signatures declare, such as sigfactory's own, which are not
    # among these declarations. A name that resolves to nothing, or to a
    # class or module alias, whose name is not the class's own, is claimed
    # with no name, and so is one in a file with directives unless it is
    # written from the top, as `::Order`, which no directive changes.
    # @rbs known: ^(String) -> bool
    #: (?^(String) -> bool) -> FalseSignatures::Claims
    def claims(known = ->(_) { false })
      relations = @written.map do |owner, how, written, context, at, directives|
        # An interface is no class or module of the app's, so its relation
        # has no name: it says only that the one who includes it holds more.
        name = written.interface? || (directives && !written.absolute?) ? nil : resolve(written, context, known)
        FalseSignatures::Claims::Relation.new(owner: owner, how: how, name: name, at: at)
      end
      FalseSignatures::Claims.new(namespaces: @namespaces, relations: relations, constants: @constants, methods: @methods, unsaid: [])
    end

    # What the one signature that the app's own files write for `new` of a
    # class takes: the types by position and the types by keyword, each the
    # union over the overloads, as RBS prints them with every name written
    # from the top. nil where there is no such signature, or where one of
    # its overloads takes more than plain positions or plain keywords. A
    # type that may mean another thing outside of the class is untyped.
    # known says what other signatures declare, as for claims.
    # @rbs name: String
    # @rbs known: ^(String) -> bool
    #: (String, ^(String) -> bool) -> [Array[String], Hash[String, String]]?
    def constructor(name, known)
      rows = @constructors[name] or return
      member, context = rows.first
      return if rows.size > 1 || context.nil? || member.nil? || member.overloading?

      places = [] #: Array[Array[String]]
      keywords = {} #: Hash[String, Array[String]]
      member.overloads.each do |overload|
        function = overload.method_type.type
        return unless function.is_a?(RBS::Types::Function) && overload.method_type.type_params.empty?
        return if function.rest_positionals || function.rest_keywords || !function.trailing_positionals.empty?

        plain = function.required_positionals + function.optional_positionals
        named = function.required_keywords.merge(function.optional_keywords)
        return unless plain.empty? || named.empty?

        plain.each_with_index { |param, index| (places[index] ||= []) << from_the_top(param.type, context, known) }
        named.each { |keyword, param| (keywords[keyword.to_s] ||= []) << from_the_top(param.type, context, known) }
      end
      [places.map { joined(_1) }, keywords.transform_values { joined(_1) }]
    end

    # @rbs name: String
    #: (String) -> bool
    def declared?(name) = @entries.key?(name)

    # Whether the signatures of a library declare the name, whatever the
    # app's own files add to it.
    # @rbs name: String
    #: (String) -> bool
    def library?(name) = @library.include?(name)

    # Whether the app's own signature files alone declare the name, and no
    # library's do. They often give a few methods of a gem's class that has
    # no signature of its own, so where a library defines the class, its
    # other methods are missing from the signatures and not from the class.
    # @rbs name: String
    #: (String) -> bool
    def own?(name) = declared?(name) && !library?(name) && !alias?(name)

    # Every class and module the declarations name.
    #: () -> Array[String]
    def names = @entries.keys.sort

    # Whether the name is a class or module alias, such as `class A = B`.
    # @rbs name: String
    #: (String) -> bool
    def alias?(name) = @entries.dig(name, :alias) || false

    # The name of the class or module itself: what an alias stands for, and
    # any other name as it is. RBS takes no second declaration of an alias,
    # so whatever adds to such a class is written on this name. Ruby and the
    # libraries move their classes and leave the old name as an alias, as
    # rbs 4.4 does with Monitor, so a name may be an alias under one version
    # and a class under another. An alias of a name that no signature
    # declares stays as it is, and alias? still says so.
    # @rbs name: String
    # @rbs seen: Set[String]
    #: (String, ?Set[String]) -> String
    def real_name(name, seen = Set.new)
      return name unless alias?(name) && seen.add?(name)

      members = @entries.fetch(name)[:members] #: Set[[Symbol, String]]
      written = members.find { _1.first == :aliased }&.last or return name
      spaces = written.start_with?("::") ? [] : name.split("::")[0...-1] || [] #: Array[String]
      path = written.delete_prefix("::")
      # RBS reads the name where the alias is written, never as the alias.
      found = spaces.size.downto(0).map { [*spaces.first(_1), path].join("::") }.find { _1 != name && @entries.key?(_1) }
      found ? real_name(found, seen) : name
    end

    # The type parameters as RBS spells them, such as "out T < Integer".
    # @rbs name: String
    #: (String) -> Array[String]
    def type_params(name) = @entries.dig(real_name(name), :type_params) || []

    # @rbs name: String
    #: (String) -> bool
    def superclass?(name) = @entries.dig(real_name(name), :superclass) || false

    # Whether a signature declares the name as a module. No class can name
    # it as its superclass then, whatever the name is in Ruby: RBS refuses a
    # class that inherits from a module.
    # @rbs name: String
    #: (String) -> bool
    def module?(name) = @entries.dig(real_name(name), :module) || false

    # Whether a library's signatures declare the name as a module, or an alias
    # stands for one of theirs. A module of the app's own that its signature
    # files open, for one method of it, is none.
    # @rbs name: String
    #: (String) -> bool
    def library_module?(name) = module?(name) && library?(real_name(name))

    # @rbs name: String
    #: (String) -> bool
    def self_type?(name) = @entries.dig(real_name(name), :self_type) || false

    # Whether the class or module declares the member: an :instance or a
    # :singleton method (an attribute or an alias declares its methods), a
    # :constant, a :type alias, or a :variable of the instance ("@name").
    # @rbs name: String
    # @rbs kind: Symbol
    # @rbs member: String
    #: (String, Symbol, String) -> bool
    def member?(name, kind, member) = @entries.dig(real_name(name), :members)&.include?([kind, member]) || false

    # The readers whose value the checker takes to stand until it sees a
    # change, as it names what a call reached (`::URI::Generic#host`), with
    # their aliases.
    #: () -> Set[String]
    def pure
      @entries.each_with_object(Set.new) do |(name, entry), found|
        own = entry[:members].filter_map { |kind, member| member if kind == :pure }
        next if own.empty?

        renamed = entry[:members].filter_map { |kind, member| member.split(" ") if kind == :alias }
        renamed.each { |given, kept| own << "##{given}" if own.include?("##{kept}") }
        own.each { found << "::#{name.delete_prefix("::")}#{_1}" }
      end
    end

    # The names of the objects' readers that some declaration says give a
    # number and that some declaration has a writer for, as `open_timeout`.
    #: () -> Set[String]
    def written_numbers
      members = @entries.each_value.flat_map { _1[:members].to_a } #: Array[[Symbol, String]]
      written = members.filter_map { |kind, member| member.delete_suffix("=") if kind == :instance && member.match?(/\A[a-z_]\w*=\z/) }.to_set
      numbers = members.filter_map { |kind, member| member if kind == :number }.to_set
      renamed = members.filter_map { |kind, member| member.split(" ") if kind == :alias }
      nil while renamed.reject! { |given, kept| numbers.include?(kept) && numbers.add(given.to_s) }
      numbers & written
    end

    # The names that some class, module, or interface declares with a block in
    # every overload, as `transaction`, with their aliases. A checker takes no
    # such method where an interface asks for one that may be called without a
    # block, though Ruby runs it with the block that the code gives.
    #: () -> Set[String]
    def taking_blocks
      members = @entries.each_value.flat_map { _1[:members].to_a } #: Array[[Symbol, String]]
      names = members.filter_map { |kind, member| member if kind == :takes_block }.to_set
      members.each { |kind, member| names << member.split(" ").fetch(0) if kind == :alias && names.include?(member.split(" ").fetch(1)) }
      names
    end

    # Whether any class, module, or interface declares a method of the
    # name. A library may call a method of a name it declares on any
    # object it is handed, as Enumerable calls each, so such a name is
    # not one whose calls the app's code shows.
    # @rbs method: String
    #: (String) -> bool
    def method_named?(method)
      names = @method_names ||= @entries.each_value.with_object(Set.new) do |entry, found|
        entry[:members].each { |kind, member| found << member if %i[instance singleton].include?(kind) }
      end #: Set[String]
      names.include?(method)
    end

    # Whether an interface declares a method of the name. A library calls
    # such a method on an object it is handed and reads what it gives, as
    # `IO.copy_stream` does with `write`.
    # @rbs method: String
    #: (String) -> bool
    def interface_method?(method) = interfaces_with(method).any?

    # The names of the interfaces that declare a method of the name, with no
    # leading colons.
    # @rbs method: String
    #: (String) -> Array[String]
    def interfaces_with(method)
      found = @interface_names ||= begin
        names = {} #: Hash[String, Array[String]]
        @entries.each do |name, entry|
          next unless name.split("::").last.to_s.start_with?("_")

          entry[:members].each { |kind, member| (names[member] ||= []) << name.delete_prefix("::") if kind == :instance }
        end
        names
      end
      found.fetch(method, [])
    end

    # Whether the class, module, or interface declares the method, or a
    # module or an interface it includes, for an :instance method, or
    # extends, for a :singleton one, declares it as an instance method. A
    # written name is tried in the namespaces of the owner's name, innermost
    # first, then at the top. The answer is kept until another declaration
    # comes, since the writer asks the same again for every class below.
    # @rbs name: String
    # @rbs kind: Symbol
    # @rbs method: String
    #: (String, Symbol, String) -> bool
    def answers?(name, kind, method)
      kept = @answers ||= {} #: Hash[[String, Symbol, String], bool]
      key = [name, kind, method] #: [String, Symbol, String]
      kept.fetch(key) { kept[key] = declares?(name, kind, method, Set.new) }
    end

    # Whether one of the classes or modules mixes the module in the way
    # given (:include, :extend, or :prepend), as a signature writes it, or
    # through a module it mixes in that way, which includes it.
    # @rbs names: Array[String]
    # @rbs how: Symbol
    # @rbs mixin: String
    # @rbs seen: Set[String]
    #: (Array[String], Symbol, String, ?Set[String]) -> bool
    def mixes?(names, how, mixin, seen = Set.new)
      names.any? do |name|
        name = real_name(name)
        next false unless seen.add?("#{how} #{name}")

        members = @entries.dig(name, :members) || Set.new #: Set[[Symbol, String]]
        members.any? do |kind, written|
          next false unless kind == how

          found = mixin_name(name, written) or next false
          real_name(found) == real_name(mixin) || mixes?([found], :include, mixin, seen)
        end
      end
    end

    private

    # answers?, with the ones already looked in, since a module may include
    # one that includes it.
    # @rbs name: String
    # @rbs kind: Symbol
    # @rbs method: String
    # @rbs seen: Set[String]
    #: (String, Symbol, String, Set[String]) -> bool
    def declares?(name, kind, method, seen)
      name = real_name(name)
      return false unless seen.add?("#{kind} #{name}")
      return true if member?(name, kind, method)

      how = kind == :singleton ? :extend : :include
      members = @entries.dig(name, :members) || Set.new #: Set[[Symbol, String]]
      members.any? do |member_kind, written|
        next false unless member_kind == how

        mixin = mixin_name(name, written) or next false
        declares?(mixin, :instance, method, seen)
      end
    end

    # @rbs owner: String
    # @rbs written: String
    #: (String, String) -> String?
    def mixin_name(owner, written)
      return written.delete_prefix("::") if written.start_with?("::")

      parts = owner.split("::")
      parts.size.downto(0).map { [*parts.first(_1), written].join("::") }.find { @entries.key?(_1) }
    end

    # What one declaration of the app's claims, and each declaration in it.
    # context holds the names of the declarations around it, innermost
    # first, as RBS resolves a name written there.
    # @rbs decl: untyped
    # @rbs namespace: RBS::Namespace
    # @rbs context: Array[String]
    # @rbs directives: bool
    #: (untyped, RBS::Namespace, Array[String], bool) -> void
    def claim(decl, namespace, context, directives)
      case decl
      when RBS::AST::Declarations::Class, RBS::AST::Declarations::Module
        full = decl.name.with_prefix(namespace)
        name = full.to_s.delete_prefix("::")
        superclass = decl.is_a?(RBS::AST::Declarations::Class) ? decl.super_class : nil
        kind = decl.is_a?(RBS::AST::Declarations::Class) ? "class" : "module"
        @namespaces << FalseSignatures::Claims::Namespace.new(name: name, kind: kind, at: place(decl.location))
        # RBS reads a superclass in the declarations around the class, and
        # its members in the class itself.
        @written << [name, "superclass", superclass.name, context, place(superclass.location), directives] if superclass
        members(name, full.to_namespace, decl.members, [name, *context], directives)
      when RBS::AST::Declarations::Constant
        full = decl.name.with_prefix(namespace)
        owner = full.namespace.empty? ? "Object" : full.namespace.to_type_name.to_s.delete_prefix("::")
        @constants << FalseSignatures::Claims::Constant.new(owner: owner, name: full.name.to_s, at: place(decl.location))
      end
    end

    # The members of one declaration. A `private` or `public` line sets the
    # visibility of the instance methods and attributes after it, and RBS
    # makes initialize and its kin private unless a member says otherwise;
    # a singleton method is public unless it says otherwise.
    # @rbs owner: String
    # @rbs namespace: RBS::Namespace
    # @rbs members: Array[untyped]
    # @rbs context: Array[String]
    # @rbs directives: bool
    #: (String, RBS::Namespace, Array[untyped], Array[String], bool) -> void
    def members(owner, namespace, members, context, directives)
      section = "public"
      members.each do |member|
        case member
        when RBS::AST::Members::Public then section = "public"
        when RBS::AST::Members::Private then section = "private"
        when RBS::AST::Members::InstanceVariable
          # Only an absolute name has the same meaning in the Ruby
          # annotation and the signature, regardless of lexical scope.
          type = member.type.to_s
          if type.match?(/\A(?:::[A-Z]\w*)+\?\z/)
            @optional_variables << ["::#{owner}", member.name.to_s, "#{type.delete_suffix("?")} | nil"]
          end
        when RBS::AST::Members::MethodDefinition
          name = member.name.to_s
          shapes = member.overloads.filter_map { shape(_1.method_type) }
          written = member.visibility&.to_s
          (@constructors[owner] ||= []) << [member, directives ? nil : context] if name == "new" && member.kind == :singleton
          case member.kind
          when :instance
            claim_method(owner, name, false, written || (PRIVATE_BY_NAME.include?(name) ? "private" : section), shapes, member)
          when :singleton
            claim_method(owner, name, true, written || "public", shapes, member)
          else
            # `def self?.x` is a public singleton method and a private
            # instance method, as module_function makes them.
            claim_method(owner, name, true, written || "public", shapes, member)
            claim_method(owner, name, false, written || "private", shapes, member)
          end
        when RBS::AST::Members::AttrReader, RBS::AST::Members::AttrWriter, RBS::AST::Members::AttrAccessor
          singleton = member.kind == :singleton
          visibility = member.visibility&.to_s || (singleton ? "public" : section)
          name = member.name.to_s
          at = place(member.location)
          unless member.is_a?(RBS::AST::Members::AttrWriter)
            claim_method(owner, name, singleton, visibility, [attribute_shape(0, "()", at)], member)
          end
          unless member.is_a?(RBS::AST::Members::AttrReader)
            claim_method(owner, "#{name}=", singleton, visibility, [attribute_shape(1, "(#{member.type})", at)], member)
          end
        when RBS::AST::Members::Alias
          # An alias is as visible as what it names, which may be declared
          # anywhere, so it claims only that the method is there.
          claim_method(owner, member.new_name.to_s, member.kind == :singleton, nil, [], member)
        when RBS::AST::Members::Include, RBS::AST::Members::Extend, RBS::AST::Members::Prepend
          how = { RBS::AST::Members::Include => "include", RBS::AST::Members::Extend => "extend" }.fetch(member.class, "prepend")
          @written << [owner, how, member.name, context, place(member.location), directives]
        when RBS::AST::Declarations::Base
          claim(member, namespace, context, directives)
        end
      end
    end

    # @rbs owner: String
    # @rbs name: String
    # @rbs singleton: bool
    # @rbs visibility: String?
    # @rbs shapes: Array[FalseSignatures::Shape]
    # @rbs member: untyped
    #: (String, String, bool, String?, Array[FalseSignatures::Shape], untyped) -> void
    def claim_method(owner, name, singleton, visibility, shapes, member)
      @methods << FalseSignatures::Claims::Method.new(owner: owner, name: name, singleton: singleton, visibility: visibility,
                                                       shapes: shapes, at: place(member.location))
    end

    # @rbs types: Array[String]
    #: (Array[String]) -> String
    def joined(types) = types.include?("untyped") ? "untyped" : types.uniq.join(" | ")

    # A type with each class name written from the top, or untyped where it
    # holds anything but classes, literals, nil, bool, and what is made of
    # them: self, a type variable, an interface, or an alias.
    # @rbs type: untyped
    # @rbs context: Array[String]
    # @rbs known: ^(String) -> bool
    #: (untyped, Array[String], ^(String) -> bool) -> String
    def from_the_top(type, context, known)
      absolute = placed(type, context, known) or return "untyped"
      absolute.to_s
    end

    # @rbs type: untyped
    # @rbs context: Array[String]
    # @rbs known: ^(String) -> bool
    #: (untyped, Array[String], ^(String) -> bool) -> untyped
    def placed(type, context, known)
      case type
      when RBS::Types::Bases::Nil, RBS::Types::Bases::Bool, RBS::Types::Bases::Any, RBS::Types::Literal then type
      when RBS::Types::ClassInstance, RBS::Types::ClassSingleton
        name = resolve(type.name, context, known) or return
        top = RBS::TypeName.parse("::#{name}")
        return RBS::Types::ClassSingleton.new(name: top, args: [], location: nil) if type.is_a?(RBS::Types::ClassSingleton)

        args = type.args.map { placed(_1, context, known) or return }
        RBS::Types::ClassInstance.new(name: top, args: args, location: nil)
      when RBS::Types::Optional
        inner = placed(type.type, context, known) or return
        RBS::Types::Optional.new(type: inner, location: nil)
      when RBS::Types::Union, RBS::Types::Tuple
        types = type.types.map { placed(_1, context, known) or return }
        type.class.new(types: types, location: nil)
      end
    end

    # The calls one overload allows, nil for `(?)`, which allows any.
    # @rbs method_type: RBS::MethodType
    #: (RBS::MethodType) -> FalseSignatures::Shape?
    def shape(method_type)
      function = method_type.type
      return nil unless function.is_a?(RBS::Types::Function)

      FalseSignatures::Shape.new(
        required: function.required_positionals.size, optional: function.optional_positionals.size,
        rest: !function.rest_positionals.nil?, trailing: function.trailing_positionals.size,
        required_keywords: function.required_keywords.keys.map(&:to_s), optional_keywords: function.optional_keywords.keys.map(&:to_s),
        keyword_rest: !function.rest_keywords.nil?, text: "(#{function.param_to_s})", at: place(method_type.location)
      )
    end

    # An attribute's reader takes nothing, and its writer one argument.
    # @rbs required: Integer
    # @rbs text: String
    # @rbs at: FalseSignatures::Place
    #: (Integer, String, FalseSignatures::Place) -> FalseSignatures::Shape
    def attribute_shape(required, text, at)
      FalseSignatures::Shape.new(required: required, optional: 0, rest: false, trailing: 0, required_keywords: [],
                                 optional_keywords: [], keyword_rest: false, text: text, at: at)
    end

    # @rbs location: untyped
    #: (untyped) -> FalseSignatures::Place
    def place(location) = FalseSignatures::Place.new(path: location.buffer.name.to_s, line: location.start_line, column: location.start_column)

    # The absolute name of a written class or module name, as RBS resolves
    # it: an absolute name as it is, and otherwise the head of the name
    # tried in each declaration around it, innermost first, then at the
    # top. nil when it names nothing declared, or an alias.
    # @rbs written: RBS::TypeName
    # @rbs context: Array[String]
    # @rbs known: ^(String) -> bool
    #: (RBS::TypeName, Array[String], ^(String) -> bool) -> String?
    def resolve(written, context, known)
      found = ->(name) { declared?(name) || known.call(name) } #: ^(String) -> bool
      path = written.to_s
      name =
        if written.absolute? then path.delete_prefix("::")
        else
          head, *rest = path.split("::")
          base = [*context.map { "#{_1}::#{head}" }, head.to_s].find(&found) or return nil
          [base, *rest].join("::")
        end
      found.call(name) && !alias?(name) ? name : nil
    end

    # @rbs name: RBS::TypeName
    #: (RBS::TypeName) -> Hash[Symbol, untyped]
    def entry(name)
      params = [] #: Array[String]
      @entries[name.to_s.delete_prefix("::")] ||= { type_params: params, superclass: false, self_type: false, alias: false, module: false, members: Set.new }
    end

    # @rbs decl: untyped
    # @rbs namespace: RBS::Namespace
    #: (untyped, RBS::Namespace) -> void
    def walk(decl, namespace)
      case decl
      when RBS::AST::Declarations::Class, RBS::AST::Declarations::Module
        name = decl.name.with_prefix(namespace)
        entry = entry(name)
        entry[:type_params] = decl.type_params.map(&:to_s) unless decl.type_params.empty?
        entry[:superclass] ||= decl.is_a?(RBS::AST::Declarations::Class) && !decl.super_class.nil?
        entry[:self_type] ||= decl.is_a?(RBS::AST::Declarations::Module) && !decl.self_types.empty?
        entry[:module] ||= decl.is_a?(RBS::AST::Declarations::Module)
        section = :public
        decl.members.each do |member|
          section = :private if member.is_a?(RBS::AST::Members::Private)
          section = :public if member.is_a?(RBS::AST::Members::Public)
          member(entry, member, name.to_namespace, section)
        end
      when RBS::AST::Declarations::Interface
        name = decl.name.with_prefix(namespace)
        decl.members.each { member(entry(name), _1, name.to_namespace) }
      when RBS::AST::Declarations::ClassAlias, RBS::AST::Declarations::ModuleAlias
        entry = entry(decl.new_name.with_prefix(namespace))
        entry[:alias] = true
        entry[:members] << [:aliased, decl.old_name.to_s]
      when RBS::AST::Declarations::Constant
        name = decl.name.with_prefix(namespace)
        # A constant at the top is Object's, as Ruby sets it.
        owner = name.namespace.empty? ? RBS::TypeName.parse("::Object") : name.namespace.to_type_name
        entry(owner)[:members] << [:constant, name.name.to_s]
      when RBS::AST::Declarations::TypeAlias
        name = decl.name.with_prefix(namespace)
        entry(name.namespace.to_type_name)[:members] << [:type, name.name.to_s] unless name.namespace.empty?
      end
    end

    # @rbs entry: Hash[Symbol, untyped]
    # @rbs member: untyped
    # @rbs namespace: RBS::Namespace
    # @rbs section: Symbol
    #: (Hash[Symbol, untyped], untyped, RBS::Namespace, ?Symbol) -> void
    def member(entry, member, namespace, section = :public)
      members = entry[:members] #: Set[[Symbol, String]]
      case member
      when RBS::AST::Members::MethodDefinition
        kinds = member.kind == :singleton_instance ? %i[instance singleton] : [member.kind]
        kinds.each { members << [_1, member.name.to_s] }
        selfish = member.kind == :singleton ? nil : self_result(member)
        members << [selfish, member.name.to_s] if selfish
        # The overloads as written, so a record's interface can give the
        # method its own parameters with the receiver read as the record:
        # RBS::Test asks that Ruby's parameter list can take each overload.
        members << [:overloads, "#{member.name} #{member.overloads.map(&:method_type).join("\n | ")}"] if selfish && !member.overloading? && member.kind == :instance
        members << [:takes_block, member.name.to_s] if !member.overloading? && !member.overloads.empty? && member.overloads.all? { _1.method_type.block&.required }
        kinds.each { members << [:typed_block, "#{_1 == :singleton ? "." : "#"}#{member.name}"] } if member.overloads.any? { typed_block?(_1.method_type.block) }
        visibility = member.visibility || (member.kind == :singleton ? :public : section)
        members << [:private, member.name.to_s] if visibility == :private && member.kind != :singleton
        members << [:number, member.name.to_s] if member.kind == :instance && member.overloads.any? { number?(_1.method_type.type.return_type) }
        kinds.each { members << [:pure, "#{_1 == :singleton ? "." : "#"}#{member.name}"] } if [member, *member.overloads].any? { |each| each.annotations.any? { _1.string == "pure" } }
      when RBS::AST::Members::AttrReader, RBS::AST::Members::AttrWriter, RBS::AST::Members::AttrAccessor
        name = member.name.to_s
        members << [member.kind, name] << [:pure, "#{member.kind == :singleton ? "." : "#"}#{name}"] unless member.is_a?(RBS::AST::Members::AttrWriter)
        members << [member.kind, "#{name}="] unless member.is_a?(RBS::AST::Members::AttrReader)
        members << [:number, name] if member.kind == :instance && !member.is_a?(RBS::AST::Members::AttrWriter) && number?(member.type)
        # An attribute declares its instance variable too, unless it says
        # it has none.
        members << [:variable, (member.ivar_name || "@#{name}").to_s] if member.kind == :instance && member.ivar_name != false
      when RBS::AST::Members::InstanceVariable
        members << [:variable, member.name.to_s]
      when RBS::AST::Members::Alias
        members << [member.kind, member.new_name.to_s]
        members << [:alias, "#{member.new_name} #{member.old_name}"] if member.kind == :instance
      when RBS::AST::Members::Include
        members << [:include, member.name.to_s]
      when RBS::AST::Members::Extend
        members << [:extend, member.name.to_s]
      when RBS::AST::Members::Prepend
        members << [:prepend, member.name.to_s]
      when RBS::AST::Declarations::Constant
        members << [:constant, member.name.name.to_s] if member.name.namespace.empty?
        walk(member, namespace) unless member.name.namespace.empty?
      when RBS::AST::Declarations::Base
        walk(member, namespace)
      end
    end

    # Whether a type names one of Ruby's numbers.
    # @rbs type: untyped
    #: (untyped) -> bool
    def number?(type) = type.to_s.match?(/\b(?:Integer|Float|Numeric|Rational|int|float|real)\b/)

    # Whether a block's type says more than that there is one, as
    # `(untyped) -> untyped` does.
    # @rbs block: untyped
    #: (untyped) -> bool
    def typed_block?(block)
      return false unless block

      !block.self_type.nil? || [*block.type.each_type].any? { !_1.is_a?(RBS::Types::Bases::Any) }
    end

    # Whether an instance method can hand its receiver on, as `tap` and
    # Active Record's `reload` say with `self`: :returns_self where every
    # overload returns exactly the receiver, :mentions_self where some
    # overload names it otherwise, as `self?` does or a block that takes
    # it, as `then` does, and nil where none does. An overload that
    # extends another declaration's (`...`) may stand beside one that does
    # not name it, so it counts as naming it otherwise. A type that names
    # the receiver's class by its name is read as another object of the
    # class, which is what it says.
    # @rbs member: RBS::AST::Members::MethodDefinition
    #: (RBS::AST::Members::MethodDefinition) -> Symbol?
    def self_result(member)
      types = member.overloads.map(&:method_type)
      return unless types.any? { |type| type.each_type.any? { names_receiver?(_1) } }
      return :mentions_self if member.overloading?

      types.all? { receiver?(_1.type.return_type) } ? :returns_self : :mentions_self
    end

    # @rbs type: RBS::Types::t
    #: (RBS::Types::t) -> bool
    def receiver?(type) = type.is_a?(RBS::Types::Bases::Self) || type.is_a?(RBS::Types::Bases::Instance)

    # @rbs type: RBS::Types::t
    #: (RBS::Types::t) -> bool
    def names_receiver?(type) = receiver?(type) || type.each_type.any? { names_receiver?(_1) }

    public

    # The modules that the declarations of a class or module include or
    # prepend, and those of these.
    # @rbs name: String
    # @rbs seen: Set[String]
    #: (String, ?Set[String]) -> Set[String]
    def mixed_into(name, seen = Set.new)
      (@entries.dig(real_name(name), :members) || Set.new).each do |kind, written|
        next unless %i[include prepend].include?(kind)

        mixin = mixin_name(name, written)
        mixed_into(mixin, seen) if mixin && seen.add?(mixin)
      end
      seen
    end

    # The instance methods the class or module declares, then those of the
    # modules its declarations include, latest first as Ruby looks there,
    # each with whether its result can be the receiver (Declarations#self_result):
    # :returns_self, :mentions_self, or :other. The first declaration of a
    # name is the one Ruby reaches.
    # @rbs name: String
    # @rbs seen: Set[String]
    #: (String, ?Set[String]) -> Hash[String, Symbol]
    def instance_results(name, seen = Set.new)
      name = real_name(name)
      return {} unless seen.add?(name)

      members = @entries.dig(name, :members) || Set.new #: Set[[Symbol, String]]
      found = {} #: Hash[String, Symbol]
      members.each { |kind, method| found[method] = :other if kind == :instance }
      members.each { |kind, method| found[method] = :mentions_self if kind == :mentions_self }
      members.each { |kind, method| found[method] = :returns_self if kind == :returns_self && found[method] == :other }
      members.select { _1.first == :include }.reverse_each do |_, written|
        mixin = mixin_name(name, written) or next
        instance_results(mixin, seen).each { |method, kind| found[method] ||= kind }
      end
      # An alias answers what the method it copies answers where it is
      # declared, its own or a module's.
      members.each do |kind, pair|
        next unless kind == :alias

        new_name, old_name = pair.split(" ", 2)
        found[new_name.to_s] = found.fetch(old_name.to_s, :other)
      end
      found
    end

    # The overloads of each instance method of instance_results that a
    # declaration writes in one piece, as RBS prints them, and nil for a
    # method Ruby keeps private: a private one is no method an interface
    # can hold, and Ruby makes initialize_copy and its kin private
    # whatever a declaration says. The first declaration of a name is the
    # one Ruby reaches.
    # @rbs name: String
    # @rbs seen: Set[String]
    #: (String, ?Set[String]) -> Hash[String, String?]
    def instance_overloads(name, seen = Set.new)
      name = real_name(name)
      return {} unless seen.add?(name)

      members = @entries.dig(name, :members) || Set.new #: Set[[Symbol, String]]
      found = {} #: Hash[String, String?]
      members.each do |kind, text|
        next unless kind == :overloads

        method, type = text.split(" ", 2)
        found[method.to_s] = absolute(type.to_s, name)
      end
      members.each { |kind, method| found[method] = nil if kind == :private || PRIVATE_BY_NAME.include?(method) }
      members.select { _1.first == :include }.reverse_each do |_, written|
        mixin = mixin_name(name, written) or next
        instance_overloads(mixin, seen).each { |method, type| found[method] = type unless found.key?(method) }
      end
      # An alias takes the overloads of the method it copies, its own or a
      # module's, as instance_results reads it.
      members.each do |kind, pair|
        next unless kind == :alias

        new_name, old_name = pair.split(" ", 2)
        found[new_name.to_s] = found[old_name.to_s] if found.key?(old_name.to_s) && !found.key?(new_name.to_s)
      end
      found
    end

    # The overloads a declaration of owner writes, with each relative name
    # made absolute where it can only mean the class at the top: owner is
    # at the top, and nothing declares the name inside owner. nil where a
    # name may mean another class, or RBS does not read the text, so the
    # method is written as taking anything.
    # @rbs text: String
    # @rbs owner: String
    #: (String, String) -> String?
    def absolute(text, owner)
      return nil if owner.include?("::")

      types = text.split(/\n \| /).map do |overload|
        type = RBS::Parser.parse_method_type(overload) or return nil
        type.map_type do |part|
          next part unless part.respond_to?(:map_type_name)

          part.map_type_name do |name, _, _|
            next name if name.absolute?
            return nil if declared?("#{owner}::#{name}")

            name.absolute!
          end
        end
      end
      types.join("\n | ")
    rescue RBS::ParsingError
      nil
    end

  end
end
