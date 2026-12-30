# frozen_string_literal: true

# Loaded with -r into the run of an app's tests. It holds each value that
# reaches a place of the plan (plan.rb) to the type written there and counts,
# place by place, what kept the type and what broke it. It only reads: it
# calls no method of the app but `respond_to?`, for a type that is an interface,
# and never raises into the run.
#
# One trace of all calls, filtered by path, and not one trace a method: a
# method that is defined late or again needs no second look that way.
# The app's own bundle first, so that no other json is loaded ahead of it.
require "bundler/setup" if ENV["BUNDLE_GEMFILE"]
require "json"

module HeldTypes
  PLAN = JSON.parse(File.read(ENV.fetch("HELD_PLAN")))
  OUT = ENV.fetch("HELD_OUT")
  ROOT = File.join(PLAN.fetch("root"), "")
  INTERFACES = PLAN.fetch("interfaces").transform_values { _1&.map(&:to_sym) }
  ABOVE = PLAN.fetch("above")
  ROWS = PLAN.fetch("places").to_h { [_1.fetch("id"), _1] }
  # How many elements of a collection are looked at. A longer one is sampled,
  # and what a sample does not break is held in part only.
  LOOK = 500
  # The defs whose nil may stand for another value (plan.rb).
  JUMPS = PLAN.fetch("jumps").to_h { [_1, true] }

  # A test may stub Process.pid.
  PID = Process.method(:pid)
  CLASS = Kernel.instance_method(:class)
  KIND = Kernel.instance_method(:is_a?)
  NAME = Module.instance_method(:name)
  IS = Module.instance_method(:===)
  RESPOND = Kernel.instance_method(:respond_to?)
  IVAR = Kernel.instance_method(:instance_variable_get)
  HAS = Kernel.instance_method(:instance_variable_defined?)
  SIZE = Array.instance_method(:size)
  AT = Array.instance_method(:[])
  # A class of the app may give any of these a body of its own.
  SAME = BasicObject.instance_method(:equal?)
  ANCESTORS = Module.instance_method(:ancestors)
  BELOW = Module.instance_method(:<=)
  SINGLETON = Module.instance_method(:singleton_class?)
  ATTACHED = Class.instance_method(:attached_object)
  SUPERCLASS = Class.instance_method(:superclass)
  BODY = Module.instance_method(:instance_method)
  BODIES = Module.instance_method(:instance_methods)
  OPEN = Module.instance_method(:method_defined?)
  CLOSED = Module.instance_method(:private_method_defined?)
  DEFINED = Module.instance_method(:const_defined?)
  GET = Module.instance_method(:const_get)
  AUTOLOAD = Module.instance_method(:autoload?)
  KEY = Hash.instance_method(:key?)
  FETCH = Hash.instance_method(:fetch)
  PAIRS = Hash.instance_method(:each_pair)
  KEYS = Hash.instance_method(:size)
  FROM = Range.instance_method(:begin)
  TO = Range.instance_method(:end)
  BY_ID = Hash.instance_method(:compare_by_identity?)
  LIST = Hash.instance_method(:to_a)
  METHOD = Kernel.instance_method(:method)
  SPELLED = [String, Symbol, Integer, TrueClass, FalseClass].to_h { [_1.name, _1.instance_method(:to_s)] }

  # Whether a value is of a type: :yes, :no, or :part where what could be
  # asked holds and something was left open (`untyped` inside, an empty list,
  # a class that only RBS has).
  module Judge
    WORST = { yes: 0, part: 1, no: 2 }.freeze

    class << self
      def ask(value, type, me)
        case type[0]
        when "top" then :yes
        when "any" then :part
        when "bot" then :no
        when "nil" then yes(nil.equal?(value))
        when "bool" then yes(true.equal?(value) || false.equal?(value))
        when "self" then yes(Module === me ? Module === value && BELOW.bind_call(value, me) : IS.bind_call(CLASS.bind_call(me), value))
        when "instance" then yes(IS.bind_call(Module === me ? me : CLASS.bind_call(me), value))
        when "or" then type[1].map { ask(value, _1, me) }.min_by { WORST[_1] }
        when "and" then all(type[1].map { ask(value, _1, me) })
        when "literal" then yes(NAME.bind_call(CLASS.bind_call(value)) == type[1] && SPELLED.fetch(type[1]).bind_call(value) == type[2])
        when "proc" then IS.bind_call(Proc, value) ? :part : :no
        when "tuple" then IS.bind_call(Array, value) && SIZE.bind_call(value) == type[1].size ? all(type[1].each_with_index.map { |t, i| ask(AT.bind_call(value, i), t, me) }) : :no
        when "record" then record(value, type[1], me)
        when "interface" then interface(value, type[1])
        when "singleton" then singleton(value, type[1])
        when "class" then instance(value, type[1], type[2], me)
        end
      end

      def key(kind, name) = kind == "Symbol" ? name.to_sym : (kind == "Integer" ? name.to_i : name)

      # The class a name stands for now, asked each time since code may be loaded again; :late for one that is not loaded, so
      # that no value is of it, and nil for one that is in RBS alone.
      def const(name)
        # Ruby warns of a deprecated constant each time it is asked for.
        warns = Warning[:deprecated]
        Warning[:deprecated] = false if warns
        scope = Object
        name.delete_prefix("::").split("::").each do |part|
          return nil unless Module === scope && DEFINED.bind_call(scope, part, Object.equal?(scope))
          return :late if AUTOLOAD.bind_call(scope, part, false)

          scope = GET.bind_call(scope, part, Object.equal?(scope))
        end
        Module === scope ? scope : nil
      rescue NameError
        nil
      ensure
        Warning[:deprecated] = true if warns
      end

      private

      def yes(held) = held ? :yes : :no
      def all(parts) = parts.max_by { WORST[_1] } || :yes

      def record(value, fields, me)
        return :no unless IS.bind_call(Hash, value)

        seen = 0
        plain = Hash.equal?(CLASS.bind_call(value)) && !BY_ID.bind_call(value)
        asked = fields.map do |kind, name, type, required|
          key = key(kind, name)
          # A class below Hash may keep its keys in another form, and one by identity finds no equal key.
          next (plain ? (required ? :no : :yes) : :part) unless KEY.bind_call(value, key)

          seen += 1
          ask(FETCH.bind_call(value, key), type, me)
        end
        # A key that the type does not name leaves it open whether the value is of it.
        all(asked + (KEYS.bind_call(value) > seen ? [:part] : []))
      end

      def interface(value, name)
        names = INTERFACES[name] or return :part
        return :part if IS.bind_call(BasicObject, value) && !IS.bind_call(Kernel, value)

        yes(names.all? { value.respond_to?(_1) })
      rescue StandardError
        :part
      end

      def singleton(value, name)
        return :no unless Module === value

        klass = const(name)
        klass.nil? ? :part : yes(!:late.equal?(klass) && BELOW.bind_call(value, klass))
      end

      def instance(value, name, args, me)
        klass = const(name)
        return :no if :late.equal?(klass)
        if klass.nil?
          above = ABOVE.fetch(name, []).filter_map { const(_1) }.first
          return above.nil? || :late.equal?(above) || IS.bind_call(above, value) ? :part : :no
        end
        return :no unless IS.bind_call(klass, value)
        return :yes if args.empty?

        elements(value, klass, args, me)
      end

      # What a list, a set, a hash or a range holds. Any other generic object
      # is not asked: an enumerator would run its block.
      def elements(value, klass, args, me)
        if klass.equal?(Array) || (defined?(Set) && klass.equal?(Set))
          list = klass.equal?(Array) ? value : Set.instance_method(:to_a).bind_call(value)
          size = SIZE.bind_call(list)
          return :part if size.zero?

          step = size > LOOK ? size.fdiv(LOOK) : 1
          all(Array.new([size, LOOK].min) { ask(AT.bind_call(list, (_1 * step).floor), args[0], me) } + (size > LOOK ? [:part] : []))
        elsif klass.equal?(Hash)
          pairs = []
          PAIRS.bind_call(value) { |key, held| pairs << ask(key, args[0], me) << ask(held, args[1], me); break if pairs.size >= LOOK * 2 }
          pairs << :part if KEYS.bind_call(value) > LOOK
          pairs.empty? ? :part : all(pairs)
        elsif klass.equal?(Range)
          all([FROM.bind_call(value), TO.bind_call(value)].map { ask(_1, args[0], me) })
        else
          :part
        end
      end
    end
  end

  # What one process saw. A place's row: calls that kept the type in full
  # and in part, the ones that broke it by the shape of the value, and
  # which members of its union some value was of.
  module Tally
    @pid = nil
    class << self
      attr_accessor :test

      def rows
        return @rows if @pid == PID.call

        # A forked worker starts with none of what its parent counted.
        @pid = PID.call
        @tests = 0
        @missing = Hash.new(0)
        @trouble = Hash.new(0)
        # A process that ends with exit! writes no tally, and report.rb tells by this file.
        File.write("#{OUT}.#{@pid}.open", "")
        @rows = {}
      end

      def row(id) = rows[id] ||= { "yes" => 0, "part" => 0, "left" => 0, "raised" => 0, "unset" => 0, "tests" => {}, "members" => {}, "no" => {} }
      def tests! = (rows; @tests += 1)
      def missing(what) = (rows; @missing[what] += 1)
      def trouble(error) = (rows; @trouble["#{error.class}: #{error.message[0, 120]} #{error.backtrace&.first}"] += 1)

      def write
        rows
        File.write("#{OUT}.#{PID.call}.json", JSON.generate("tests" => @tests, "rows" => @rows, "missing" => @missing, "trouble" => @trouble))
        File.delete("#{OUT}.#{@pid}.open") if File.exist?("#{OUT}.#{@pid}.open")
      end

      # A parameter's value may be of any overload. A result has to be of each
      # overload that the call may have taken: one of some of them is held in part.
      def put(id, value, types, me, optional: false, result: false)
        row = row(id)
        verdicts = types.map { Judge.ask(value, _1, me) }.uniq
        verdict = verdicts.min_by { Judge::WORST[_1] } or return
        verdict = :part if result && verdicts.size > 1
        # A nil in a parameter that has a default may be that default.
        return row["left"] += 1 if verdict == :no && optional && nil.equal?(value)

        row["tests"][test.to_s] ||= true if row["tests"].size < 40
        members(row, value, types, me)
        return row[verdict.to_s] += 1 unless verdict == :no

        fake = types.any? { fake?(value, _1, me) }
        said = "#{shape(value)}#{" (fake)" if fake}"
        seen = row["no"][said] ||= { "count" => 0, "fake" => fake, "at" => [] }
        seen["count"] += 1
        seen["at"] << [test.to_s, *lines] if seen["at"].size < 6
        [id, said]
      end

      # Takes back a break that turned out to be no result.
      def unput(id, said)
        row = row(id)
        seen = row["no"][said] or return
        seen["at"].pop
        row["no"].delete(said) if (seen["count"] -= 1).zero?
        row["left"] += 1
      end

      # Whether only an object of the tests' own keeps a value from the type.
      # In a collection, each element that breaks the type has to be one.
      def fake?(value, type, me)
        return type[1].any? { fake?(value, _1, me) } if type[0] == "or"

        inside = case NAME.bind_call(CLASS.bind_call(value))
                 when "Array"
                   # A splat reads the list with no call of its methods.
                   list = [*value]
                   type[0] == "tuple" ? (list.zip(type[1]) if list.size == type[1].size) : (list.map { [_1, type[2][0]] } if type[1] == "::Array" && type[2][0])
                 when "Set" then Set.instance_method(:to_a).bind_call(value).map { [_1, type[2][0]] } if type[1] == "::Set" && type[2][0]
                 when "Hash"
                   if type[0] == "record"
                     fields = type[1].map { |kind, name, of, required| [Judge.key(kind, name), of, required] }
                     # A key that is missing is no work of a test's object.
                     return false if fields.any? { |key, _, required| required && !KEY.bind_call(value, key) }

                     fields.filter_map { |key, of, _| [FETCH.bind_call(value, key), of] if KEY.bind_call(value, key) }
                   elsif type[1] == "::Hash" && type[2].size == 2 then LIST.bind_call(value).flat_map { |key, held| [[key, type[2][0]], [held, type[2][1]]] }
                   end
                 end
        return double?(value) unless inside

        broke = inside.select { |held, of| Judge.ask(held, of, me) == :no }
        !broke.empty? && broke.all? { |held, of| fake?(held, of, me) }
      end

      def unfit(id, fake)
        seen = row(id)["no"]["fits no overload#{" (fake)" if fake}"] ||= { "count" => 0, "fake" => fake, "at" => [] }
        seen["count"] += 1
        seen["at"] << [test.to_s, *lines] if seen["at"].size < 6
      end

      private

      def members(row, value, types, me)
        return unless types.size == 1 && types[0][0] == "or"

        types[0][1].each_with_index { |type, at| row["members"][at] ||= true if !row["members"][at] && Judge.ask(value, type, me) != :no }
      end

      def lines = caller_locations(4, 80).filter_map { |at| (path = at.absolute_path.to_s).start_with?(ROOT) && "#{path.delete_prefix(ROOT)}:#{at.lineno}" }.first(7)

      def shape(value, depth = 0)
        klass = CLASS.bind_call(value)
        return "singleton(#{NAME.bind_call(value)})" if Module === value
        return NAME.bind_call(klass) || "anonymous < #{NAME.bind_call(SUPERCLASS.bind_call(klass))}" unless depth < 2 && (klass.equal?(Array) || klass.equal?(Hash))

        inside = (klass.equal?(Array) ? [*value].first(20) : LIST.bind_call(value).first(20).flatten(1)).map { shape(_1, depth + 1) }.uniq.sort.join(" | ")
        "#{klass}[#{inside}]"
      end

      # An object that only the tests have: of a mocking library, or of a class
      # that a file under test/ or spec/ defines. Nothing says where a class
      # with no name was made but its methods; one with none counts as the app's.
      def double?(value)
        klass = Module === value ? value : CLASS.bind_call(value)
        name = NAME.bind_call(klass)
        return true if name&.match?(/\A(Mocha|Minitest::Mock|RSpec::Mocks)(::|\z)/)

        # A class of the app that a test opens too has methods from both.
        places = [(Object.const_source_location(name) if name), *BODIES.bind_call(klass, false).map { BODY.bind_call(klass, _1).source_location }].compact
        !places.empty? && places.all? { File.expand_path(_1&.first.to_s).match?(%r{\A#{Regexp.escape(ROOT)}(test|spec)/}) }
      rescue StandardError
        false
      end
    end
  end

  module Trace
    # What another thread sends waits until the watcher is done, so that no rescue here takes it.
    LATER = { Exception => :never }.freeze
    @files = {}
    @owners = {}.compare_by_identity
    @variables = {}.compare_by_identity
    @above = {}.compare_by_identity
    @modules = {}.compare_by_identity
    @readers = Hash.new { |all, name| all[name] = [] }
    ROWS.each_key { |id| kind, owner, name = id.split(" ", 3); @readers[owner] << [name.to_sym, id] if kind == "variable" && ROWS[id]["shape"] }
    # A reader that Ruby made shows no call to a trace: its variable answers for it.
    @made = {}
    ROWS.each { |id, row| next unless id.start_with?("result ") && id =~ /\Aresult (.+)#(\w+)\z/ && row["overloads"].any?; @made[[$1, $2.to_sym]] = id }

    class << self
      def own?(path)
        held = @files[path]
        held.nil? ? @files[path] = path.start_with?(ROOT) && path.delete_prefix(ROOT).match?(%r{\A(app|lib)/.*\.rb\z}) : held
      end

      # Whether the class has its name of a constant; one that Ruby makes up, or a temporary one, goes.
      def lasts?(klass) = (name = NAME.bind_call(klass)) && klass.equal?(Judge.const(name))

      def owner(klass)
        kept = @owners[klass] and return kept

        name = if SINGLETON.bind_call(klass)
          object = ATTACHED.bind_call(klass)
          Module === object ? "#{NAME.bind_call(object)}." : "#{NAME.bind_call(CLASS.bind_call(object))}#"
        else
          "#{NAME.bind_call(klass)}#"
        end
        # A class that `new` makes runs its block before a constant names it.
        lasts?(Module === object ? object : klass) ? @owners[klass] = name : name
      end

      def called(tp)
        frames = (Thread.current[:held_frames] ||= [])
        nils.clear
        forget { true } if frames.empty?
        key = "#{owner(tp.defined_class)}#{tp.callee_id}"
        row = ROWS["result #{key}"]
        # The method may replace a value that was read before it ran.
        variables(tp.self)
        unset(tp.self) unless tp.method_id == :initialize
        frames.push([tp.method_id, Thread.current[:held_raises].to_i, nil, tp.self, "#{tp.path.delete_prefix(ROOT)}:#{tp.lineno}"])
        return Tally.missing("#{key} #{tp.path.delete_prefix(ROOT)}:#{tp.lineno}") unless row

        fits = row["overloads"]
        parameters = tp.parameters
        return if parameters.empty? || fits.empty? || fits[0]["slots"].empty?

        values = arguments(parameters, tp.binding)
        row["solid"].each { |slot| values[slot][0] = :req if %i[opt key].include?(values[slot]&.first) }
        fits[0]["slots"].each_key do |slot|
          kind, value = values[slot]
          next unless kind

          types = fits.map { _1["slots"].fetch(slot) }
          id = "parameter #{key} #{slot}"
          if kind == :rest then value.each { Tally.put(id, _1, types, tp.self) }
          elsif kind == :keyrest then value.each { |_, held| Tally.put(id, held, types, tp.self) }
          else Tally.put(id, value, types, tp.self, optional: kind == :opt || kind == :key)
          end
        end
        # Which overloads the arguments fit says which results may come.
        return unless fits.size > 1

        fit = fits.select { |each| each["slots"].all? { |slot, type| !values[slot] || fits?(values[slot], type, tp.self) } }
        frames.last[2] = fit
        return unless fit.empty?

        fake = fits.any? { |each| each["slots"].all? { |slot, type| !values[slot] || fits?(values[slot], type, tp.self) || doubles?(values[slot], type, tp.self) } }
        # Each value may be of some overload while no overload takes them together.
        fits[0]["slots"].each_key { |slot| Tally.unfit("parameter #{key} #{slot}", fake) if fits.map { _1["slots"][slot] }.uniq.size > 1 }
      end

      def fits?(given, type, me)
        kind, value = given
        case kind
        when :rest then value.all? { Judge.ask(_1, type, me) != :no }
        when :keyrest then value.each_value.all? { Judge.ask(_1, type, me) != :no }
        # A nil there may be the default.
        when :opt, :key then nil.equal?(value) || Judge.ask(value, type, me) != :no
        else Judge.ask(value, type, me) != :no
        end
      end

      def doubles?(given, type, me)
        kind, value = given
        list = kind == :rest ? value : (kind == :keyrest ? value.values : [value])
        list.all? { Judge.ask(_1, type, me) != :no || Tally.fake?(_1, type, me) }
      end

      # The raises that nothing rescued yet: when each came, how deep the def
      # is that it leaves now, and the places it left, each with whether it is typed `bot`.
      Flight = Struct.new(:number, :depth, :past)
      # The breaks by a nil of the defs that came back with no call since.
      def nils = Thread.current[:held_nils] ||= []
      # The raises that no longer fly and were not rescued yet, held weakly.
      def told = Thread.current[:held_told] ||= ObjectSpace::WeakMap.new
      def forget = flying.delete_if { |error, flight| yield(flight) && (told[error] = true) }
      def flying = Thread.current[:held_flying] ||= {}.compare_by_identity
      def depth = Thread.current[:held_frames]&.size.to_i

      def raised(error)
        number = Thread.current[:held_raises] = Thread.current[:held_raises].to_i + 1
        flying[error] = Flight.new(number, depth, [])
      end

      # A rescue ends the raise it caught, and shows that the raise did come out
      # of each def it left: an ensure or a throw may drop one on the way, and
      # the def then gives a nil that looks the same.
      def rescued(error)
        flight = flying.delete(error)
        unless flight
          # A raise that came in the last instant of this trace was not told to
          # it, so the defs that it left just now looked as if they gave nil.
          # Ruby tells no raise of a stack that ran out either, but a def of
          # the app that came back before it is no part of that.
          nils.each { Tally.unput(*_1) }.clear unless told.key?(error) || SystemStackError === error || NoMemoryError === error
          return
        end

        flight.past.each { |id, never| (row = Tally.row(id))["left"] -= 1; row[never ? "yes" : "raised"] += 1 }
      end

      # A def was left: the newest raise goes on into its caller, and an older
      # one that was in that def has lost its place to it.
      def left(before)
        newest = flying.each_value.max_by(&:number)
        newest.depth = depth if newest && newest.depth >= before
        forget { |flight| flight.depth > depth }
      end

      # The slots of a call by the names TypeBreakdown gives them.
      def arguments(parameters, frame)
        counts = Hash.new(0)
        trailing = false
        # Of two parameters with one name, Ruby gives the first alone.
        twice = parameters.map(&:last).tally.select { _2 > 1 }
        parameters.each_with_object({}) do |(kind, name), found|
          next if %i[block nokey noblock].include?(kind)

          trailing = true if %i[opt rest].include?(kind)
          slot = if %i[key keyreq].include?(kind) then "key:#{name}"
                 else
                   place = kind == :req && trailing ? "post" : (%i[req opt].include?(kind) ? "place" : kind.to_s)
                   "#{place}:#{(counts[place] += 1) - 1}"
                 end
          found[slot] = [kind, frame.local_variable_get(name)] if name && !twice.key?(name) && name.match?(/\A[[:alpha:]_]/)
        end
      end

      def returned(tp)
        frames = Thread.current[:held_frames] || []
        before = frames.size
        flights = flying.values.select { _1.depth >= before }
        # A def that a default of its own left came back with no call: no frame is its.
        at = frames.rindex { _1[0] == tp.method_id }
        frame = at && frames.slice!(at..).first
        left(before)
        me = tp.self
        variables(me)
        # An object that its own initialize goes on to fill is not looked at yet.
        unset(me) unless frames.any? { _1[0] == :initialize && SAME.bind_call(_1[3], me) }
        value = tp.return_value
        nils.clear unless nil.equal?(value)
        row = ROWS["result #{owner(tp.defined_class)}#{tp.callee_id}"] or return
        # Ruby gives nil for a def that a raise left, which is no result.
        # For `bot` that is just what the type says, once the raise is rescued outside.
        flown = frame ? flights.select { _1.number > frame[1] } : []
        if nil.equal?(value) && (frame.nil? || flown.any?)
          Tally.row(row["id"])["left"] += 1
          said = frame && frame[2] || row["overloads"]
          flown.max_by(&:number).past << [row["id"], !said.empty? && said.all? { _1["result"][0] == "bot" }] if flown.any?
          return
        end

        return Tally.row(row["id"])["left"] += 1 if nil.equal?(value) && JUMPS[frame[4]]

        fits = frame && frame[2] || row["overloads"]
        # An overload that hangs on a block, or on how many arguments came, is not told here.
        # No overload took the arguments, so none says what comes back.
        return Tally.row(row["id"])["left"] += 1 if fits.empty? && !row["overloads"].empty?

        broke = Tally.put(row["id"], value, fits.map { _1["result"] }, me, result: true) unless fits.empty?
        nils << broke if Array === broke && nil.equal?(value)
      end

      def variables(me)
        return if Module === me

        held_of(me).each do |variable, id, types, reader|
          next unless HAS.bind_call(me, variable)

          value = IVAR.bind_call(me, variable)
          Tally.put(id, value, types, me)
          Tally.put(reader[0], value, reader[1], me, result: true) if reader
        end
      end

      # A variable that an object has not set, or no longer has, gives nil to
      # who reads it, and no trace shows whether someone did. A reader that Ruby
      # made is held in part only then; for the variable it is counted apart.
      def unset(me)
        return if Module === me

        held_of(me).each do |variable, id, types, reader|
          next if HAS.bind_call(me, variable)

          Tally.row(id)["unset"] += 1 if types.all? { Judge.ask(nil, _1, me) == :no }
          Tally.row(reader[0])["part"] += 1 if reader && reader[1].all? { Judge.ask(nil, _1, me) == :no }
        end
      end

      # A module may come to one object by extend, or to a class once its
      # objects are there, so the ancestors kept for a class do not say it.
      def held_of(me)
        klass = CLASS.bind_call(me)
        above = @above[klass] ||= ANCESTORS.bind_call(klass).to_h { [_1, true] }.compare_by_identity
        kept = @variables[klass] || above.keys.flat_map { variables_in(_1) }
        @variables[klass] ||= kept if lasts?(klass)
        late = @modules.keys.select { !above.key?(_1) && KIND.bind_call(me, _1) }
        late.empty? ? kept : kept + late.flat_map { @variables[_1] ||= variables_in(_1) }
      end

      def variables_in(above)
        name = NAME.bind_call(above)
        return [] unless name && @readers.key?(name)

        @readers[name].map { |variable, id| [variable, id, [ROWS[id]["shape"]], reader(above, name, variable)] }
      end

      def opened(space) = (@modules[space] = true if !(Class === space) && @readers.key?(NAME.bind_call(space)))

      def reader(klass, owner, variable)
        name = variable.to_s.delete_prefix("@").to_sym
        id = @made[[owner, name]] or return
        return unless OPEN.bind_call(klass, name) || CLOSED.bind_call(klass, name)

        # An alias keeps the name of the reader it stands for, which reads another variable.
        body = BODY.bind_call(klass, name)
        [id, ROWS[id]["overloads"].map { _1["result"] }] if body.original_name == name && body.source_location && RubyVM::InstructionSequence.of(body).nil?
      end

      def start
        TracePoint.new(:call, :return, :raise, :rescue, :class) do |tp|
          Thread.handle_interrupt(LATER) { seen(tp) }
        rescue Exception => e # rubocop:disable Lint/RescueException
          # Only what another thread or a trap sent, as a timeout does, comes out of there.
          # Ruby traces no raise in here, so it is told where it goes on.
          raised(e)
          raise
        end.enable
      end

      def seen(tp)
        case tp.event
        when :class then opened(tp.self) unless SINGLETON.bind_call(tp.self)
        when :raise then raised(tp.raised_exception)
        when :rescue then rescued(tp.raised_exception)
        else
          return unless tp.defined_class

          if ModelReaders::NAMES.key?(tp.callee_id)
            tp.event == :call ? ModelReaders.called(tp) : ModelReaders.returned(tp)
          end
          return unless own?(tp.path)

          tp.event == :call ? called(tp) : returned(tp)
        end
      rescue StandardError => e
        # What a signal's trap raised in here is the app's own.
        raise unless e.backtrace&.first.to_s.start_with?(__dir__)

        Tally.trouble(e)
      end
    end
  end

  # A test that a method_missing answers has no file.
  def self.file(test, name)
    METHOD.bind_call(test, name).source_location&.first.to_s
  rescue NameError
    ""
  end

  # The test that runs now, by its file and name.
  module Runs
    def run(...)
      file = HeldTypes.file(self, name)
      Tally.tests!
      Tally.test = "#{file.delete_prefix(ROOT)} #{name}"
      super
    end
  end

  # The example of RSpec that runs now, by its place.
  module Examples
    def run(...)
      Tally.tests!
      Tally.test = location.to_s.delete_prefix("./")
      super
    end
  end
end

require_relative "model_readers"
HeldTypes::Tally.test = "boot"
# Registered ahead of the test framework's own, so that it runs behind the
# tests, in a forked worker too.
at_exit { HeldTypes::Tally.write }
HeldTypes::Tally.rows
HeldTypes::Trace.start
require_relative "template_values" if HeldTypes::PLAN.key?("templates")
# Each framework's tests are named once the class that runs them is there.
hook = TracePoint.new(:end) do
  HeldTypes::Values.hook if defined?(HeldTypes::Values)
  if defined?(Minitest::Test) && Minitest::Test.method_defined?(:before_setup) && !(Minitest::Test <= HeldTypes::Runs)
    Minitest::Test.prepend(HeldTypes::Runs)
  end
  if defined?(RSpec::Core::Example) && RSpec::Core::Example.method_defined?(:run) && !(RSpec::Core::Example <= HeldTypes::Examples)
    RSpec::Core::Example.prepend(HeldTypes::Examples)
  end
end
hook.enable
