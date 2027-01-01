# frozen_string_literal: true
# rbs_inline: enabled

require_relative "bodies"

module Sigfactory
  # Says, inside a booted app, what the app holds of each method of a
  # library that a shipped contract stands on: the body the def has in the
  # gem of the app's bundle, as a digest, and whether that def is the one
  # Ruby runs. A digest says what the file holds; Ruby can still run
  # another body under the same name, from a module prepended to the owner
  # or from a file that opens the class again. So the owner is asked.
  #
  # That check is about the owner alone. For a method a contract types,
  # the app also says what answers the name ahead of the owner, in any
  # class or module that has the owner: a type of the owner's method is
  # not the type of what such a one runs.
  #
  # Reflect loads this file, and through it Bodies and TreeDigest, only
  # when the request names a method: they need Prism, which every Ruby
  # sigfactory runs on ships, and an app no contract speaks of boots as it
  # did without them. It writes no absolute path into an answer: a gem's
  # folder is another one on each machine.
  module Definitions
    # A key of Bodies: the nesting, whether the def is in `class << self`,
    # `#` or `.`, the name, and the place among the defs of that name.
    KEY = /\A((?:[A-Z]\w*)(?:::[A-Z]\w*)*)(::<<self)?([#.])(.+?)(?:@\d+)?\z/ #: Regexp

    # The values of the booted app that a premise stands on and no def
    # holds, by the name the premise gives in place of a key: each read
    # gives the values by the class that holds them. Rails stops a
    # controller's before callbacks once one has rendered, redirected, or
    # raised through the terminator of its process_action chain, which a
    # lambda in the body of an `included` block makes for each class that
    # includes the module, and a class can define the chain again. So each
    # controller class the app holds is asked.
    VALUES = {
      "ActionController process_action terminator" => lambda do
        controller = Object.const_get(:ActionController) #: untyped
        roots = [controller.const_get(:Base), controller.const_get(:API)] #: Array[untyped]
        (roots + roots.flat_map(&:descendants)).to_h { [_1.name.to_s, _1.__callbacks.fetch(:process_action).config[:terminator]] }
      end
    }.freeze #: Hash[String, ^() -> Hash[String, untyped]]

    # One answer per asked method, in the order asked. asked is the
    # request's list: the gem, the path in it, and the keys. root is the
    # app's folder, which a file of the app is named from, and specs the
    # gems of the bundle by name.
    # @rbs asked: Array[Hash[String, untyped]]
    # @rbs root: String
    # @rbs specs: Hash[String, untyped]
    #: (Array[Hash[String, untyped]], String, ?Hash[String, untyped]) -> Array[Hash[Symbol, untyped]]
    def self.read(asked, root, specs = Gem.loaded_specs)
      asked.flat_map do |row|
        name = row.fetch("gem") #: String
        path = row.fetch("path") #: String
        spec = specs[name]
        file = spec && real(File.join(spec.full_gem_path, path))
        source = file && File.file?(file) ? File.read(file) : nil
        row.fetch("keys").map do |key|
          digest, state, detail = answer(key, file, source, root, spec ? ["unwritten", "the gem has no such file"] : gemless(key))
          { gem: name, version: spec&.version&.to_s, path: path, key: key, digest: digest, state: state, detail: detail }
        end
      end
    end

    # The answer for a method of a gem that the bundle lacks. An app that
    # holds the owner all the same, as a copy of the gem in a folder of its
    # own, runs a def that no premise speaks of.
    # @rbs key: String
    #: (String) -> [String, String]
    def self.gemless(key)
      owner = KEY.match(key)&.[](1)
      return ["displaced", "the bundle has no such gem, and the app defines #{owner} without it"] if owner && constant(owner)

      ["missing", "the bundle has no such gem"]
    end

    # @rbs key: String
    # @rbs file: String?
    # @rbs source: String?
    # @rbs root: String
    # @rbs lacking: [String, String]
    #: (String, String?, String?, String, [String, String]) -> [String?, String, String?]
    def self.answer(key, file, source, root, lacking)
      return [nil, lacking[0], lacking[1]] unless file && source
      return value(key, file, source, root) if VALUES.key?(key)

      listed = Bodies.digest(source, key) or return [nil, "unwritten", "the file has no such def"]
      digest, reason = listed
      return [nil, "unread", reason] unless digest

      state, detail = running(key, file, source, root)
      [digest, state, detail]
    end

    # A value that no def holds, as VALUES reads it: active with the
    # digest of the lambda when every class holds one that starts on the
    # same line of this file, else why not. An error of the read says
    # that the app holds no such value.
    # @rbs key: String
    # @rbs file: String
    # @rbs source: String
    # @rbs root: String
    #: (String, String, String, String) -> [String?, String, String?]
    def self.value(key, file, source, root)
      held = begin
        VALUES.fetch(key).call
      rescue StandardError => e
        return [nil, "missing", "the app holds no such value (#{e.class})"]
      end
      lines = held.map do |owner, found|
        at = found.respond_to?(:source_location) ? found.source_location : nil #: Array[untyped]?
        return [nil, "displaced", "#{owner} holds one that Ruby wrote"] unless at
        return [nil, "displaced", "#{owner} holds one from #{place(at[0], root)}"] unless real(at[0]) == file

        at[1]
      end.uniq
      return [nil, "displaced", "the classes hold ones from #{lines.size} lines"] unless lines.size == 1

      line = lines.fetch(0) #: Integer
      digest = Bodies.lambda_at(source, line) or return [nil, "unread", "no one lambda of a known form starts on line #{line}"]
      [digest, "active", nil]
    end

    # Whether the def with this key in this file is what its owner answers
    # the name with.
    # @rbs key: String
    # @rbs file: String
    # @rbs source: String
    # @rbs root: String
    #: (String, String, String, String) -> [String, String?]
    def self.running(key, file, source, root)
      match = KEY.match(key) or return ["unsettled", "the nesting names no class or module"]
      owner = constant(match[1].to_s) or return ["unloaded", "the app cannot load #{match[1]}"]
      # A def in the block of `Name = Struct.new(...) do` is that class's.
      Bodies.made_in(source, key).each do |name|
        owner = constant("#{Module.instance_method(:name).bind_call(owner)}::#{name}") or return ["unloaded", "the app cannot load #{match[1]}::#{name}"]
      end
      target = defining(owner, match[4].to_s.to_sym)
      target = Kernel.instance_method(:singleton_class).bind_call(owner) if match[2] || match[3] == "."
      # Response initializes @headers through its local alias of Rack::Headers.
      if key == "ActionDispatch::Response#initialize@0"
        headers = constant("Rack::Headers")
        unless headers && BasicObject.instance_method(:equal?).bind_call(headers, constant("ActionDispatch::Response::Headers"))
          return ["displaced", "the response no longer uses Rack::Headers"]
        end
      end
      # The factory names both constructors without a leading ::. A
      # constant on the factory itself wins over its enclosing module.
      if key == "RSpec::Expectations::ExpectationTarget.for@0"
        %i[ValueExpectationTarget BlockExpectationTarget].each do |name|
          if Module.instance_method(:const_defined?).bind_call(owner, name, false)
            return ["displaced", "the factory shadows #{name}"]
          end
        end
      end
      # file_fixture looks up Pathname without a leading ::, in the
      # enclosing modules and the ancestors of FileFixtures first.
      if key == "ActiveSupport::Testing::FileFixtures#file_fixture@0"
        # A BasicObject subclass can include FileFixtures without Kernel.
        # Its method_missing can turn the missing-file branch into a return.
        below(owner).each do |host|
          next unless Class === host

          raising = begin
            Module.instance_method(:instance_method).bind_call(host, :raise)
          rescue NameError
            nil
          end
          unless raising && raising.owner == Kernel && raising.original_name == :raise && !raising.source_location
            return ["displaced", "a file fixture host does not use Kernel#raise"]
          end
        end
        support = constant("ActiveSupport") or return ["unloaded", "ActiveSupport is missing"]
        testing = constant("ActiveSupport::Testing") or return ["unloaded", "ActiveSupport::Testing is missing"]
        chain = Module.instance_method(:ancestors).bind_call(owner)
        if [support, testing, *chain].any? { |mod| Module.instance_method(:const_defined?).bind_call(mod, :Pathname, false) }
          return ["displaced", "a nested Pathname shadows the file fixture constructor"]
        end
      end
      # TimeZone#local uses ActiveSupport::TimeWithZone without a leading
      # ::. A closer ActiveSupport changes which constructor it calls.
      if key == "ActiveSupport::TimeZone#local@0"
        outer = constant("ActiveSupport") or return ["unloaded", "ActiveSupport is missing"]
        chain = Module.instance_method(:ancestors).bind_call(owner)
        defined_here = Module.instance_method(:const_defined?)
        same = BasicObject.instance_method(:equal?)
        if [outer, *chain].any? { |mod| !same.bind_call(mod, Object) && defined_here.bind_call(mod, :ActiveSupport, false) }
          return ["displaced", "a nested ActiveSupport shadows the time zone constructor"]
        end
      end
      # DSL#page names Capybara lexically. A nested constant can
      # redirect the call without replacing either method. The pool
      # also uses Capybara::Session inside the singleton class.
      if key == "Capybara::DSL#page@0"
        outer = constant("Capybara") or return ["unloaded", "Capybara is missing"]
        scopes = [owner, outer, Kernel.instance_method(:singleton_class).bind_call(outer)]
        # A constant defined by an included or prepended module also
        # wins over the top-level binding. Check each table directly so
        # Object's own Capybara does not count as a shadow.
        ancestors = Module.instance_method(:ancestors)
        present = Module.instance_method(:const_defined?)
        identical = BasicObject.instance_method(:equal?)
        if scopes.any? { |scope| ancestors.bind_call(scope).any? { |mod| !identical.bind_call(mod, Object) && present.bind_call(mod, :Capybara, false) } }
          return ["displaced", "a nested Capybara shadows the session provider"]
        end
      end
      # Syntax.enable_expect installs this nested def on the matcher
      # host with module_exec. Check that host, including its ancestors,
      # against the exact nested def before trusting the factory call.
      if key == "RSpec::Expectations::Syntax#expect@0"
        target = constant("RSpec::Matchers")
        return ["unloaded", "RSpec has no matcher host"] unless target
      end
      # This def sits in config.instance_exec. The receiver is the
      # existing configuration, not the module that encloses the def.
      if key == "RSpec::Rails#infer_spec_type_from_file_location!@0"
        config = constant("RSpec")&.instance_variable_get(:@configuration)
        return ["unloaded", "RSpec has no configuration"] unless config

        target = Kernel.instance_method(:singleton_class).bind_call(config)
      end
      active = begin
        Module.instance_method(:instance_method).bind_call(target, match[4].to_s.to_sym)
      rescue NameError
        return ["displaced", "#{match[1]} does not answer the name"]
      end
      at, line = active.source_location
      same = BasicObject.instance_method(:equal?)
      unless same.bind_call(active.owner, target)
        ancestors = Module.instance_method(:ancestors).bind_call(target)
        first = ancestors.index { |item| same.bind_call(item, active.owner) }
        position = ancestors.index { |item| same.bind_call(item, target) }
        # Module#name, not the owner's own: a module can define name, and
        # one with none must not put an address into the facts.
        named = Module.instance_method(:name).bind_call(active.owner) || "a module with no name"
        return ["displaced", "#{named} is prepended and answers first"] if first && position && first < position

        return ["unsettled", "#{match[1]} does not define the name itself"]
      end
      return ["displaced", "defined again in #{place(at, root)}"] unless at && real(at) == file

      found = Bodies.around(source, line, digests: false)
      return ["displaced", "defined again by something that is not a def of the name"] unless found && found.key.sub(/@\d+\z/, "") == key.sub(/@\d+\z/, "")
      return ["displaced", "#{found.key} answers"] unless found.key == key

      ["active", nil]
    end

    # The module that holds the def of a name written in owner's text:
    # owner, or its ClassMethods where owner has no method of the name,
    # since Active Support's `class_methods` evaluates its block there.
    # Which def answers there is still read from the file by its line.
    # @rbs owner: untyped
    # @rbs name: Symbol
    #: (untyped, Symbol) -> untyped
    def self.defining(owner, name)
      holds = ->(mod) { %i[method_defined? private_method_defined?].any? { Module.instance_method(_1).bind_call(mod, name) } }
      return owner if holds.(owner) || !Module.instance_method(:const_defined?).bind_call(owner, :ClassMethods, false)

      nested = Module.instance_method(:const_get).bind_call(owner, :ClassMethods, false)
      Module === nested && holds.(nested) ? nested : owner
    end

    # One answer per method a contract types, in the order asked: whether
    # the owner defines the name itself, the file that definition is
    # written in, and what answers the name ahead of the owner. A row with
    # answered_by asks about a class the library made for a value of the
    # app, which answers the name with that module's def: the answer is
    # that def, with its parameters, and anything else that answers for
    # the class or a class below it is ahead. A module that such classes
    # include is asked about by them (hosts).
    # @rbs asked: Array[Hash[String, untyped]]
    # @rbs root: String
    #: (Array[Hash[String, untyped]], String) -> Array[Hash[Symbol, untyped]]
    def self.typed(asked, root)
      # Every lookup runs before the modules are listed, so a module that
      # a later lookup loads is asked about for each row, and the process's
      # modules are walked once for all rows, not once a row: the walk took
      # most of the time a boot spent here.
      holders = asked.map { constant(_1.fetch("owner")) }
      ancestors = asked.each_with_index.map do |row, index|
        ancestor = row["answered_by"]&.then { |answered_by| constant(answered_by) }
        row["name"] == "new" && Class.equal?(ancestor) ? maker(holders[index]) : ancestor
      end
      under = below_each(holders.compact)
      asked.each_with_index.map do |row, index|
        holder = holders[index]
        ancestor = ancestors[index]
        owner = row.fetch("owner") #: String
        name = row.fetch("name") #: String
        shared = hosts(holder, ancestor, under.fetch(holder)) if holder && ancestor
        own = if row["public_call"]
                # A public send sees inherited methods but cannot call a private override.
                holder && public_target(holder, name.to_sym)
              elsif name == "new" && row["answered_by"] == "Class" && holder && !public_target(holder, :new)
                # A private constructor can send the call to method_missing.
                nil
              elsif shared then ancestor && answered(shared.fetch(0), name.to_sym, ancestor)
              elsif row["answered_by"] then holder && ancestor && answered(holder, name.to_sym, ancestor)
              else holder && own_method(holder, name.to_sym)
              end
        # A constructor outside the bundle and the app has no recorded
        # path either. Check the body before written loses that distinction.
        if own && name == "new" && row["answered_by"] == "Class"
          own = nil if own.source_location || own.original_name != :new || from_block?(own)
        end
        state = if holder.nil? then "unloaded"
                elsif own then "defined"
                else "absent"
                end
        file, line = own&.source_location
        gem, path = own ? written(file, root) : [nil, nil]
        sends = row["compiled"]
        defined_as, defined_by = if own.nil? then ["none", nil]
                                 elsif sends && compiled?(own, sends) then ["batch", nil]
                                 else definition(file, line, name, original: own.original_name.to_s, reader: !reads(own).nil?)
                                 end
        answer = { owner: owner, name: name, state: state, gem: gem, path: path, defined_as: defined_as, defined_by: defined_by, reads: own && reads(own),
                   ahead: own && !row["public_call"] ? ahead(holder, name.to_sym, ancestor || holder, shared || under.fetch(holder)) : [] } #: Hash[Symbol, untyped]
        answer[:parameters] = own.parameters.map { |kind, parameter| [kind, parameter].compact.map(&:to_s) } if own && (row["answered_by"] || row["public_call"])
        answer
      end
    end

    # Who answers each method asked: the first def Ruby finds from the
    # owner, whichever class or module holds it, with the name it was
    # defined with. A module prepended to the owner is found first, so it
    # is named in place of the method behind it.
    #
    # A gem can put one of Ruby's own bodies behind another name, as
    # `Time.alias_method :hour, :zone` does, and Ruby then names no file. So
    # a method is "ruby" only where a Ruby that loaded nothing else answers
    # with the same one. A name such a Ruby does not know, as a library's
    # alias of `<`, is "compiled" where Ruby names no file and no block made
    # it, and any other method is the "library"'s.
    # @rbs asked: Array[Hash[String, untyped]]
    # @rbs root: String
    #: (Array[Hash[String, untyped]], String) -> Array[Hash[Symbol, untyped]]
    def self.answering(asked, root)
      bare = asked.empty? ? {} : bare_ruby(asked.map { "#{_1.fetch("owner")}##{_1.fetch("name")}" }) #: Hash[String, String]
      asked.map do |row|
        owner = row.fetch("owner") #: String
        name = row.fetch("name") #: String
        holder = constant(owner)
        found = holder && begin
          Module.instance_method(:instance_method).bind_call(holder, name)
        rescue NameError
          nil
        end
        file, = found&.source_location
        gem, path = found ? written(file, root) : [nil, nil]
        by = found && "#{keyed(found.owner)}##{found.original_name}"
        made = found && file.nil? && from_block?(found)
        known = bare["#{owner}##{name}"]
        kind = if found.nil? || made then "library"
               elsif known == UNKNOWN && file.nil? then "compiled"
               else known == by && ruby?(file, gem) ? "ruby" : "library"
               end
        { owner: owner, name: name, state: holder.nil? ? "unloaded" : found ? "defined" : "absent", gem: gem, path: path,
          defined_as: kind, defined_by: made ? "a block that #{by} runs" : by, reads: nil, ahead: [] } #: Hash[Symbol, untyped]
      end
    end

    # A class or module as the reviewed list keys it: the singleton class
    # of `Time` is `Time::<<self`.
    # @rbs mod: Module
    #: (Module) -> String
    def self.keyed(mod)
      of = singleton_of(mod)
      name = Module.instance_method(:name).bind_call(of || mod)
      return "a #{Class === mod ? "class" : "module"} with no name" unless name

      of ? "#{name}::<<self" : name
    end

    # What a Ruby with its own library and nothing else answers for each
    # method, as `Owner#name` with the name it was defined with: Ruby itself
    # makes an alias, as `iso8601` of `xmlschema`, and which ones differs
    # between its versions. A method it does not have is UNKNOWN. The child
    # gets no option of the bundle, which would load it.
    UNKNOWN = "-" #: String
    BARE = <<~'RUBY' #: String
      $stdin.each_line(chomp: true) do |method|
        owner, name = method.split("#", 2)
        holder = Object.const_get(owner.delete_suffix("::<<self"))
        holder = holder.singleton_class if owner.end_with?("::<<self")
        found = holder.instance_method(name)
        of = found.owner.singleton_class? ? "#{holder.attached_object}::<<self" : found.owner.name
        puts "#{method} #{of}##{found.original_name}"
      rescue NameError
        puts "#{method} -"
      end
    RUBY

    # @rbs methods: Array[String]
    #: (Array[String]) -> Hash[String, String]
    def self.bare_ruby(methods)
      said = IO.popen({ "RUBYOPT" => nil, "RUBYLIB" => nil }, [RbConfig.ruby, "--disable=gems", "-rtime", "-rdate", "-e", BARE], "r+") do |child|
        child.puts(methods)
        child.close_write
        child.read
      end #: String
      said.lines(chomp: true).to_h do |line|
        method, by = line.split(" ", 2)
        [method.to_s, by.to_s]
      end
    end

    # Whether the method runs a block or a method object that was handed to
    # define_method, as `define_method(:hour, &:zone)` hands one that has no
    # source location. Ruby's entry of such a method holds a Proc, and the
    # entry of an alias of it holds that entry. An entry is known by its
    # address, which its inspect gives: to ask one for its
    # internal_object_id makes Ruby 4.1 keep the id in a new internal object
    # that the entry then holds, so such a walk never ends.
    # @rbs method: UnboundMethod
    #: (UnboundMethod) -> bool
    def self.from_block?(method)
      require "objspace"
      objects = [method] #: Array[untyped]
      seen = Set.new #: Set[String]
      objects.each do |object|
        (ObjectSpace.reachable_objects_from(object) || []).each do |held|
          return true if Proc === held
          next unless ObjectSpace::InternalObjectWrapper === held && held.type == :T_IMEMO

          objects << held if seen.add?(held.inspect)
        end
      end
      false
    end

    # The gems that hold a part of Ruby's own classes, where a bundle has a
    # newer one than Ruby ships.
    RUBY_GEMS = %w[time date].freeze #: Array[String]

    # Whether Ruby itself defines a method with this source location: in
    # C, inside the interpreter, or in the library folder Ruby ships.
    # @rbs file: String?
    # @rbs gem: String?
    #: (String?, String?) -> bool
    def self.ruby?(file, gem)
      return true if file.nil? || file.start_with?("<internal:") || RUBY_GEMS.include?(gem)
      return false if gem

      full = real(file) or return false
      home = real(RbConfig::CONFIG["rubylibdir"].to_s)
      !home.nil? && full.start_with?("#{home}/") && !full.start_with?("#{home}/gems/")
    end

    # @rbs holder: Module
    # @rbs name: Symbol
    #: (Module, Symbol) -> UnboundMethod?
    def self.public_target(holder, name)
      Module.instance_method(:public_instance_method).bind_call(holder, name)
    rescue NameError
      nil
    end

    # The def of the ancestor that the class answers the name with, nil
    # when the class does not have the ancestor or the ancestor does not
    # define the name. A module prepended to the class may answer first;
    # it is ahead, and the def behind it is still the ancestor's.
    # @rbs holder: Module
    # @rbs name: Symbol
    # @rbs ancestor: Module
    #: (Module, Symbol, Module) -> UnboundMethod?
    def self.answered(holder, name, ancestor)
      return nil unless Module.instance_method(:<=).bind_call(holder, ancestor)

      behind(Module.instance_method(:instance_method).bind_call(holder, name), ancestor)
    rescue NameError
      nil
    end

    # The classes that a module stands for where it does not have the
    # ancestor itself, as a concern of the controllers: its code runs on
    # their objects, so each of them is to answer with the ancestor's def.
    # nil for a class, for a module that has the ancestor, and where the
    # module has a host without it.
    # @rbs holder: Module
    # @rbs ancestor: Module
    # @rbs under: Array[Module]
    #: (Module, Module, Array[Module]) -> Array[Module]?
    def self.hosts(holder, ancestor, under)
      has = Module.instance_method(:<=)
      return nil if Class === holder || has.bind_call(holder, ancestor)

      same = BasicObject.instance_method(:equal?)
      hosts = under.reject { same.bind_call(_1, holder) }
      hosts unless hosts.empty? || !hosts.all? { has.bind_call(_1, ancestor) }
    end

    # Who holds Ruby's own `new` for the class whose own object is given:
    # SafeBuffer inherits String.new. Rack::Headers inherits Hash.new
    # on Ruby 4.1, but on Ruby 4.0 Hash itself inherits Class#new.
    # Look behind any prepends so that ahead still reports them.
    # @rbs holder: Module?
    #: (Module?) -> Module
    def self.maker(holder)
      return Class unless holder

      [String, Hash].each do |base|
        factory = Kernel.instance_method(:singleton_class).bind_call(base)
        next unless Module.instance_method(:<=).bind_call(holder, factory)
        return Class if BasicObject.instance_method(:equal?).bind_call(Hash, base) && !own_method(factory, :new)

        return factory
      end
      Class
    end

    # The instance variable a method reads when it is Ruby's own attribute
    # reader, nil for any other. Ruby says so, not the text: such a reader
    # has no instruction sequence, takes no argument, and has a source
    # location, where a method written in C has none; its original name is
    # the attribute's, also under an alias, as attr_internal leaves it. A
    # def, a define_method, and a method of a Struct each fail one test.
    # @rbs method: UnboundMethod
    #: (UnboundMethod) -> String?
    def self.reads(method)
      return nil unless method.source_location && method.arity.zero? && method.parameters.empty?
      return nil if RubyVM::InstructionSequence.of(method)

      name = method.original_name.to_s
      "@#{name}" if name.match?(/\A[a-z_]\w*\z/)
    end

    # The instructions of a method that only passes what it was given on
    # and returns what the call gives, or chooses between two such calls.
    # Any other instruction may put another value in place of the call's.
    PASSING = %i[putself putnil putobject getlocal getlocal_WC_0 setlocal setlocal_WC_0 getblockparamproxy checkkeyword branchif branchunless nop].freeze #: Array[Symbol]
    SENDING = %i[send opt_send_without_block].freeze #: Array[Symbol]
    # The bit of a call's flags that says the call is on self.
    ON_SELF = 4 #: Integer

    # Whether the method, on every way out, returns what a call of one of
    # the names on self gives, and calls nothing else. Ruby's own compiled
    # code of the method is read, since a method made from text in a batch
    # has no line of a file that shows its body. An instruction that is
    # not on the list, as a later Ruby may write for the same text, says
    # no.
    # @rbs method: UnboundMethod
    # @rbs names: Array[String]
    #: (UnboundMethod, Array[String]) -> bool
    def self.compiled?(method, names)
      code = RubyVM::InstructionSequence.of(method) or return false
      # The one list in the last place holds the instructions, with the
      # number of a line, the name of an event, and the label of a branch
      # between them. A label in front of `leave` is a second way there.
      steps = code.to_a.last.reject { _1.is_a?(Integer) || (_1.is_a?(Symbol) && _1.start_with?("RUBY_EVENT_")) } #: Array[untyped]
      made = false #: bool
      steps.each_with_index.all? do |step, index|
        next true if step.is_a?(Symbol)

        case step.first
        when :send, :opt_send_without_block
          call = step.fetch(1) #: Hash[Symbol, untyped]
          names.include?(call.fetch(:mid).to_s) && call.fetch(:flag).anybits?(ON_SELF) && step.compact.size == 2
        when :leave
          before = index.positive? ? steps.fetch(index - 1) : nil
          made = before.is_a?(Array) && SENDING.include?(before.first)
        else PASSING.include?(step.first)
        end
      end && made && code.to_a.fetch(-2).empty?
    end

    # What stands on the line Ruby names as a method's source location:
    # a def of the name; a line inside the body of another def, which
    # defined the method when it ran, as `class_eval` with `__FILE__` and
    # `__LINE__` names a line of its string, with that def's key; or
    # another statement, such as a `delegate` call, with its digest. A
    # def's key says which def it is and not what its body holds: a
    # contract stands on that body as a premise, and the premise holds the
    # digest. The innermost statement that starts on the line is
    # the one: a call in a class body holds no statement of its own on
    # that line. A shared line, as the one a reader of attr_internal names,
    # does not say which method it made; that is for a contract to refuse.
    # Of another name of a def, as `alias to_a to_ary` gives, Ruby names
    # the def's line: the `alias` that gives the name in the same file is
    # its statement where the file holds one such. A statement or a def can
    # make many methods, so one that it made under another name, which some
    # other code then gave this name, is not the method it says: that is
    # "unread", but for a reader, which says what it reads by itself.
    # @rbs file: String?
    # @rbs line: Integer?
    # @rbs name: String
    # @rbs original: String -- the name the method was defined with
    # @rbs reader: bool
    #: (String?, Integer?, String, ?original: String, ?reader: bool) -> [String, String?]
    def self.definition(file, line, name, original: name, reader: false)
      full = file && real(file)
      return ["unread", nil] unless full && line && File.file?(full)

      # Many typed methods are written in one file of a gem, and a read and
      # a parse of it for each took most of the time this method took.
      sources = (@sources ||= {}) #: Hash[String, String]
      source = sources[full] ||= File.read(full)
      parsed = (@parsed ||= {}) #: Hash[String, Prism::ParseResult]
      result = parsed[source] ||= Prism.parse(source)
      return ["def", nil] if def_at?(result.value, line, name)
      if original != name && def_at?(result.value, line, original)
        named = aliases(result.value, name, original)
        return ["statement", TreeDigest.of(named.fetch(0), result.source.encoding)] if named.one?
      end

      inside = Bodies.around(source, line, digests: false)
      renamed = original != name && !reader
      return renamed && inside.key[KEY, 4] != original ? ["unread", nil] : ["generated", inside.key] if inside
      return ["unread", nil] if renamed

      found = statement_at(result.value, line) || statement_over(result.value, source, line) or return ["unread", nil]

      ["statement", TreeDigest.of(found, result.source.encoding)]
    rescue TreeDigest::Unknown
      ["unread", nil]
    end

    # Whether a def of the name starts on the line, with no receiver or
    # `self.` (a method of the object, which Ruby asks about the same
    # way), as a statement or as the argument of one, such as `private def name`.
    # @rbs node: Prism::Node
    # @rbs line: Integer
    # @rbs name: String
    #: (Prism::Node, Integer, String) -> bool
    def self.def_at?(node, line, name)
      return true if node.is_a?(Prism::DefNode) && node.location.start_line == line && (node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)) && node.name.to_s == name

      node.compact_child_nodes.any? { (_1.location.start_line.._1.location.end_line).cover?(line) && def_at?(_1, line, name) }
    end

    # The `alias` statements that give the original method the name. One in
    # a def runs when the def does, so it is not looked for there.
    # @rbs node: Prism::Node
    # @rbs name: String
    # @rbs original: String
    #: (Prism::Node, String, String) -> Array[Prism::Node]
    def self.aliases(node, name, original)
      return [] if node.is_a?(Prism::DefNode)

      if node.is_a?(Prism::AliasMethodNode)
        given, taken = node.new_name, node.old_name
        return given.is_a?(Prism::SymbolNode) && taken.is_a?(Prism::SymbolNode) && given.unescaped == name && taken.unescaped == original ? [node] : []
      end

      node.compact_child_nodes.flat_map { aliases(_1, name, original) }
    end

    # The innermost statement of a list that starts on the line. A def's
    # own body defines nothing on the class, so it is not looked into.
    # @rbs node: Prism::Node
    # @rbs line: Integer
    #: (Prism::Node, Integer) -> Prism::Node?
    def self.statement_at(node, line)
      found = nil #: Prism::Node?
      if node.is_a?(Prism::StatementsNode)
        found = node.body.find { _1.location.start_line == line }
      end
      return found if node.is_a?(Prism::DefNode)

      node.compact_child_nodes.each do |child|
        next unless (child.location.start_line..child.location.end_line).cover?(line)

        inner = statement_at(child, line)
        found = inner if inner
      end
      found
    end

    # The statement of a class or module body that a line of a string stands
    # in, as the loop is that hands each name to `class_eval` with a heredoc,
    # `__FILE__`, and `__LINE__`: no statement starts on that line. nil where
    # the line is no line of a heredoc.
    # @rbs node: Prism::Node
    # @rbs source: String
    # @rbs line: Integer
    #: (Prism::Node, String, Integer) -> Prism::Node?
    def self.statement_over(node, source, line)
      return nil if node.is_a?(Prism::DefNode)

      node.compact_child_nodes.each do |child|
        next unless (child.location.start_line..child.location.end_line).cover?(line)

        inner = statement_over(child, source, line)
        return inner if inner
      end
      body = (node.body if node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode) || node.is_a?(Prism::SingletonClassNode))
      return nil unless body.is_a?(Prism::StatementsNode)

      found = body.body.find { (_1.location.start_line.._1.location.end_line).cover?(line) }
      found if found && heredoc_over?(found, line)
    end

    #: (Prism::Node, Integer) -> bool
    def self.heredoc_over?(node, line)
      if (node.is_a?(Prism::StringNode) || node.is_a?(Prism::InterpolatedStringNode)) && node.heredoc?
        opened = node.opening_loc
        closed = node.closing_loc
        return true if opened && closed && line > opened.start_line && line < closed.start_line
      end
      node.compact_child_nodes.any? { heredoc_over?(_1, line) }
    end

    # The class's or module's own definition of the name, nil when it has
    # none. A module prepended to it answers first, and the own one is
    # behind that.
    # @rbs holder: Module
    # @rbs name: Symbol
    #: (Module, Symbol) -> UnboundMethod?
    def self.own_method(holder, name)
      behind(Module.instance_method(:instance_method).bind_call(holder, name), holder)
    rescue NameError
      nil
    end

    # The first of the method and the ones behind it that the class or
    # module defines itself.
    # @rbs found: UnboundMethod?
    # @rbs holder: Module
    #: (UnboundMethod?, Module) -> UnboundMethod?
    def self.behind(found, holder)
      return found if found.nil? || BasicObject.instance_method(:equal?).bind_call(found.owner, holder)

      behind(found.super_method, holder)
    end

    # Each class and module that answers the name in place of the owner
    # for something that has the owner among its ancestors, the owner
    # itself among them: a subclass that defines the name again, a module
    # that stands before the owner in a class or is prepended to the owner,
    # or a class that removed the name. Every class and module
    # the process holds is asked, the singleton classes among them, since
    # a module can be mixed into any of them at any time before now. The
    # one that should answer is the owner, or the ancestor whose def a
    # class made for a value answers with.
    # @rbs owner: Module
    # @rbs name: Symbol
    # @rbs answering: Module
    # holders are the modules that have the owner among their ancestors,
    # as below gives them.
    # @rbs holders: Array[Module]
    # A module can stand ahead in some of them alone, as a module that a
    # library includes in classes of its own does. So a row of a module
    # names what it answers in: each holder, and each class above one that
    # has the owner too, since a value typed as that class may be the
    # holder's. Where one has no name the row says nothing of them.
    #: (Module, Symbol, ?Module, ?Array[Module]) -> Array[Hash[Symbol, untyped]]
    def self.ahead(owner, name, answering = owner, holders = below(owner))
      # The checked modules can define instance_method, equal?, hash
      # and eql? themselves. Asking those hooks can hide a displacement.
      lookup = Module.instance_method(:instance_method)
      same = BasicObject.instance_method(:equal?)
      found = {} #: Hash[Module, Array[Module]]
      found.compare_by_identity
      holders.each do |holder|
        answers = begin
          lookup.bind_call(holder, name).owner
        rescue NameError
          holder
        end
        (found[answers] ||= []) << holder unless same.bind_call(answers, answering)
      end
      rows = found.map do |answers, held|
        kind = if Module.instance_method(:singleton_class?).bind_call(answers) then "singleton"
               elsif Class === answers then "class"
               else "module"
               end
        row = { name: Module.instance_method(:name).bind_call(singleton_of(answers) || answers), kind: kind } #: Hash[Symbol, untyped]
        inside = within(owner, held) if kind == "module"
        inside ? row.merge(within: inside) : row
      end
      rows.uniq.sort_by { [_1.fetch(:kind).to_s, _1.fetch(:name).to_s] }
    end

    # The names of the modules given and of each class above one of them
    # that has the owner among its ancestors, nil where one has no name.
    #: (Module, Array[Module]) -> Array[String]?
    def self.within(owner, held)
      under = Module.instance_method(:<=)
      above = held.grep(Class).flat_map { |holder| Module.instance_method(:ancestors).bind_call(holder).grep(Class).select { under.bind_call(_1, owner) } }
      names = (held + above).map { Module.instance_method(:name).bind_call(_1) }.uniq
      names.include?(nil) ? nil : names.compact.sort
    end

    # The same as below for many owners. A large app holds 28,000 modules
    # and is asked about 500 owners, so each module's ancestors are looked
    # up among the owners once, in place of a question for each pair.
    # @rbs owners: Array[Module]
    #: (Array[Module]) -> Hash[Module, Array[Module]]
    def self.below_each(owners)
      found = {} #: Hash[Module, Array[Module]]
      found.compare_by_identity
      owners.each { found[_1] = [] }
      above = Module.instance_method(:ancestors)
      ObjectSpace.each_object(Module) { |mod| above.bind_call(mod).each { |owner| found[owner]&.push(mod) } }
      found
    end

    # Each of the modules that has the owner among its ancestors, the
    # owner itself among them. Every class and module the process holds is
    # asked unless the caller lists them.
    # @rbs owner: Module
    # @rbs modules: Enumerable[Module]
    #: (Module, ?Enumerable[Module]) -> Array[Module]
    def self.below(owner, modules = ObjectSpace.each_object(Module))
      under = Module.instance_method(:<=)
      modules.select { under.bind_call(_1, owner) }
    end

    # The class or module whose own object a singleton class is, nil for
    # any other module, or for the singleton of an object that is no
    # module. A singleton has no name of its own, and the caller names it
    # by its object, so a signature that declares the object's own
    # method can be told apart from one that leaves it to a mixin.
    # @rbs holder: Module
    #: (Module) -> Module?
    def self.singleton_of(holder)
      return nil unless Class === holder && Module.instance_method(:singleton_class?).bind_call(holder)

      object = Class.instance_method(:attached_object).bind_call(holder)
      Module === object ? object : nil
    end

    # The gem a file belongs to and its path in the gem; for a file of the
    # app, no gem and the path from the app's folder; neither for a file
    # of neither, or where Ruby names no file. The gems are asked first:
    # an app can keep its bundle under its own folder.
    # @rbs file: String?
    # @rbs root: String
    #: (String?, String) -> [String?, String?]
    def self.written(file, root)
      full = file && real(file) or return [nil, nil]
      Gem.loaded_specs.each_value do |spec|
        folder = real(spec.full_gem_path) or next
        return [spec.name, full.delete_prefix("#{folder}/")] if full.start_with?("#{folder}/")
      end
      full.start_with?("#{root}/") ? [nil, full.delete_prefix("#{root}/")] : [nil, nil]
    end

    # The class or module a name is bound to. The lookup may load it, as
    # the app's first use of the name would, and a hook that changes the
    # owner when it loads has then run. `Owner::<<self` names the
    # singleton class of the owner, whose instance methods are the
    # methods of the owner's own object, as the reviewed list keys them.
    # @rbs name: String
    #: (String) -> untyped
    def self.constant(name)
      base = name.delete_suffix("::<<self")
      found = Object.const_get(base)
      return nil unless Module === found

      base == name ? found : Kernel.instance_method(:singleton_class).bind_call(found)
    # A hook that the file runs may raise what it likes, as Active Storage
    # does where the app has no config/storage.yml. Ruby then loads the file
    # again at the next use, so the app cannot load it either.
    rescue LoadError, StandardError
      nil
    end

    # @rbs!
    #   self.@resolved: Hash[String, String]?
    #   self.@parsed: Hash[String, Prism::ParseResult]?
    #   self.@sources: Hash[String, String]?

    # The real path of a file, nil where there is none, kept for the rest
    # of the process where it resolves: each answer asks it of the folder
    # of every gem in the bundle.
    # @rbs path: String
    #: (String) -> String?
    def self.real(path)
      resolved = (@resolved ||= {}) #: Hash[String, String]
      resolved[path] ||= File.realpath(path)
    rescue SystemCallError
      nil
    end

    # A file as an answer names it: from the app's folder, by its gem, or
    # by its name alone.
    # @rbs file: String?
    # @rbs root: String
    #: (String?, String) -> String
    def self.place(file, root)
      return "no Ruby source" unless file

      full = real(file) || file
      return full.delete_prefix("#{root}/") if full.start_with?("#{root}/")

      Gem.loaded_specs.each_value do |spec|
        folder = real(spec.full_gem_path) or next
        return "#{spec.name}/#{full.delete_prefix("#{folder}/")}" if full.start_with?("#{folder}/")
      end
      File.basename(full)
    end
  end
end
