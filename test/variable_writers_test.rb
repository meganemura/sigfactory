# frozen_string_literal: true

require "test_helper"
require "tmpdir"
require "sigfactory/contracts"
require "sigfactory/workspace"

# A shipped type of a reader, such as `errors`, stands on the variable that
# the library keeps the value in. A write of that variable in the app's code
# takes the type away unless the text shows that it lands on another object.
# Each test hands Workspace#written_variables one text, and asks which of four
# variables it counts: one of a module that models mix in (`errors`), one of a
# controller (`request`), and two of a class's or a module's own object
# (`Time.zone`, `Rails.application`).
class VariableWritersTest < Minitest::Test
  VARIABLES = { "@errors" => :errors, "@_request" => :request, "@zone_default" => :zone, "@application" => :application }.freeze
  ALL = VARIABLES.values.freeze

  def test_flash_replacement_affects_the_delegates_but_not_the_session
    targets = %w[ActionController::Base ActionDispatch::TestProcess ActionView::Helpers::ControllerHelper]
    writes = ["request.flash = {}", "req.public_send(:flash=, {})", "req.send('flash=', {})", "req&.flash = {}", "req.method(:flash=).call({})"]
    reads = ["flash[:notice] = 'ok'", "request.flash.now[:notice] = 'ok'", "req.flash == {}", "flash.clear"]
    (writes + reads).each do |code|
      Dir.mktmpdir do |root|
        written = Sigfactory::Workspace.new(root).send(:variables_written, { "app/a.rb" => code }, Shop.facts)
        targets.each do |owner|
          assert_equal writes.include?(code), written.key?("#{owner}#flash"), code
          refute written.key?("#{owner}#session"), code
        end
      end
    end
  end

  # The classes that the signatures of Ruby declare, as a run of the command
  # hands them over.
  Declared = Struct.new(:names) { def library?(name) = names.include?(name) }

  # The variables that code with VAR in it counts as written, one at a time.
  def counted(code, path: "app/models/shift.rb")
    VARIABLES.filter_map do |variable, name|
      Dir.mktmpdir do |root|
        full = File.join(root, path)
        FileUtils.mkdir_p(File.dirname(full))
        File.write(full, code.gsub("VAR", variable))
        checked = path.start_with?("app/") ? [path] : []
        written = Sigfactory::Workspace.new(root).send(:written_variables, checked, Shop.facts, Declared.new(%w[Object Hash Module Class]))
        name if written.key?(variable)
      end
    end
  end

  def write(opening) = "#{opening}\n  def shift(value) = VAR = value\nend\n"

  def test_record_negation_needs_the_builtin_operator
    flags = ["class Flag; def ! = :other; end", "class Flag; def ! = nil; end",
             "class Flag; define_method(:!) { :other }; end", "class Flag; def !@ = :other; end"]
    regular = ["class Flag; def value = !false; end", "class Flag; def positive? = true; end"]
    (flags + regular).each do |flag|
      Dir.mktmpdir do |root|
        text = "class SpecialCustomer < Customer; #{flag}; def new_record? = Flag.new; end"
        assert Prism.parse(text).success?, text
        written = Sigfactory::Workspace.new(root).send(:variables_written, { "app/models/special_customer.rb" => text }, Shop.facts)
        %w[persisted? previously_persisted?].each do |name|
          assert_equal flags.include?(flag), written.key?("ActiveRecord::Persistence##{name} calls !"), flag
        end
      end
    end
  end

  def test_whole_params_replacement_is_distinct_from_a_parameter_write
    writes = ["self.params = :other", "controller.params = 42", "self.params = {}", "self.params = ActionController::Parameters.new",
              "self.send(:params=, 1)", "controller.public_send('params=', value)", "controller.method(:params=).call(other)",
              "self.params, rest = pair", "controller&.params = other", "self.with(params: other) { params }"]
    reads = ["params[:key] = 1", "params[:key] ||= 1", "params = {}", "params.permit(:key)", "params.require(:order)",
             "params.merge(x: 2)", "controller.params[:key] = :other", "controller.params == other", "params.delete(:key)", "params.clear"]
    (writes + reads).each do |code|
      assert_equal writes.include?(code), Sigfactory::Outline.calls(code, ["params="]).include?("params="), code
    end
    [writes.first, reads.first, "@_params = 7"].each do |code|
      Dir.mktmpdir do |root|
        text = "class OrdersController < ActionController::Base; def sample; #{code}; params; end; end"
        written = Sigfactory::Workspace.new(root).send(:variables_written, { "app/controllers/orders_controller.rb" => text }, Shop.facts)
        assert_equal code != reads.first, written.key?("@_params") || written.key?("params="), code
      end
    end
  end

  def test_collection_conversions_depend_on_dup_on_the_records_array
    writes = ["def rows.dup = :copy", "rows.define_singleton_method(:dup) { :copy }"]
    reads = ["rows.dup", "rows.map(&:dup)", "rows.size"]
    (writes + reads).each do |code|
      Dir.mktmpdir do |root|
        text = "class Clock; def read(customer); rows = customer.orders.records; #{code}; end; end"
        written = Sigfactory::Workspace.new(root).send(:variables_written, { "app/a.rb" => text }, Shop.facts)
        %w[to_a to_ary].each do |name|
          assert_equal writes.include?(code), written.key?("Order::ActiveRecord_Associations_CollectionProxy##{name} calls dup"), code
          refute written.key?("Order::ActiveRecord_Relation##{name} calls dup"), code
        end
        refute written.key?("Order::ActiveRecord_Associations_CollectionProxy#records calls dup"), code
      end
    end
  end

  def test_a_shared_zone_list_affects_numeric_lookups_of_time_and_date
    readers = Sigfactory::Contracts.expand(Sigfactory::Contracts.shipped, Shop.facts.expansions).flat_map(&:typed)
    held = readers.select { _1.variables.include?("@zones") }.map { [_1.owner, _1.name] }
    assert_equal [%w[Date::<<self current], %w[Date::<<self tomorrow], %w[Date::<<self yesterday], %w[DateTime::<<self current], %w[Time::<<self current], %w[Time::<<self zone]], held.sort
    ["ActiveSupport::TimeZone.all.unshift(zone)", "zones = TimeZone.all; zones << other", "(::ActiveSupport::TimeZone).all.unshift(Time.utc(2020))", "TimeZone.all.map(&:name)", "TimeZone.all.dup.clear"].each_with_index do |code, i|
      Dir.mktmpdir do |root|
        written = Sigfactory::Workspace.new(root).send(:variables_written, { "app/a.rb" => code }, Shop.facts)
        assert_equal i < 3, written.key?("@zones"), code
        refute written.key?("@zone_default"), code
      end
    end
  end

  def test_zone_class_storage_across_files
    %w[it _1].each do |param|
      assert Sigfactory::Outline.zone_list_safe?("TimeZone.then { #{param}.all.size }; Order.then { #{param}.all.clear }")
    end
    callers = { "caller" => "change(TimeZone, Order, zone: TimeZone, model: Order)" }
    %w[z order zone model].each do |name|
      text = "def change(z, order, zone:, model:); #{name}.all.clear; end"
      assert_equal %w[z zone].include?(name), !!Sigfactory::Outline.zone_list_write(callers.merge("method" => text)), name
    end
    ["all", "send(:all)", "method(:all).call"].product(["", ".dup"]).each do |call, copy|
      access = "#{call}#{copy}.unshift(Time.utc(2020))"
      owner = "ActiveSupport::TimeZone"
      [
        ["", "#{owner}.#{access}"],
        ["", "z = #{owner}; z.#{access}"],
        ["", "def self.apply(z) = z.#{access}; define_singleton_method(:take) { |x| apply(x) }; take(#{owner})"],
        ["", "def self.apply(z) = z.#{access}; singleton_class.define_method(:take) { apply(_1) }; take(#{owner})"],
        ["", "def self.apply(z) = z.#{access}; class << self; alias fetch_method method; end; fetch_method(:apply).call(#{owner})"],
        ["", "def self.apply(z) = z.#{access}; class << self; alias_method :fetch_method, :method; end; fetch_method(:apply).call(#{owner})"],
        ["", "def self.apply(z) = z.#{access}; send(:method, :apply).call(#{owner})"],
        ["", "def self.apply(z) = z.#{access}; klass = Proc; klass.new { apply(_1) }.call(#{owner})"],
        ["", "def self.apply(z) = z.#{access}; Object.const_get(:Proc).new { apply(_1) }.call(#{owner})"],
        ["", "def self.apply(z) = z.#{access}; f = ::Proc.new { |x| apply(x) }; f.call(#{owner})"],
        ["", "def self.apply(z) = z.#{access}; f = ::Proc.new { apply(_1) }; f.call(#{owner})"],
        ["", "def self.apply(z) = z.#{access}; f = (Proc).new { apply(it) }; f.call(#{owner})"],
        ["", "def self.apply(z) = z.#{access}; Make = Proc; f = Make.new { apply(_1) }; f.call(#{owner})"],
        ["", "def self.apply(z) = z.#{access}; def self.wrap(&b) = b; f = wrap { apply(it) }; f.call(#{owner})"],
        ["", "def self.apply(z) = z.#{access}; def self.wrap(&b) = b; f = wrap { |x| apply(x) }; f.call(#{owner})"],
        ["", "def self.apply(z) = z.#{access}; def self.wrap(&b) = b; f = wrap do |x| apply(x) end; f.call(#{owner})"],
        ["", "def self.apply(z) = z.#{access}; f = true ? method(:apply) : nil; f.call(#{owner})"],
        ["", "def self.apply(z) = z.#{access}; def self.op = method(:apply); op.call(#{owner})"],
        ["", "def self.apply(z) = z.#{access}; def self.op = method(:apply); def self.other = op; other.call(#{owner})"],
        ["", "def self.apply(z) = z.#{access}; singleton_class.instance_method(:apply).bind_call(self, #{owner})"],
        ["", "def self.apply(z) = z.#{access}; entry = {op: method(:apply)}; entry.fetch(:op).call(#{owner})"],
        ["", "def self.apply(z) = z.#{access}; def self.collect; yield #{owner}; end; collect(&method(:apply))"],
        ["", "def self.apply(z) = z.#{access}; def self.collect; yield #{owner}; end; collect { |v| apply(v) }"],
        ["", "def self.apply(z) = z.#{access}; f = method(:apply).to_proc; f.call(#{owner})"],
        ["", "def self.apply(z) = z.#{access}; @f = method(:apply); @f.call(#{owner})"],
        ["", "def self.apply(z) = z.#{access}; F = method(:apply); F.call(#{owner})"],
        ["", "def self.apply(z) = z.#{access}; class << self; alias_method :take, :apply; end; take(#{owner})"],
        ["", "def self.apply(z) = z.#{access}; class << self; alias_method 'take', 'apply'; alias pass take; end; pass(#{owner})"],
        ["", "def self.apply(z) = z.#{access}; class << self; alias_method :take, :apply; end; public_send(:take, #{owner})"],
        ["", "def self.apply(z) = z.#{access}; #{owner}.then(&method(:apply))"],
        ["", "def self.apply(z) = z.#{access}; [#{owner}].each(&public_method(:apply))"],
        ["", "def self.apply(z) = z.#{access}; f = method(:apply).to_proc; #{owner}.yield_self(&f)"],
        ["", "def self.apply(z) = z.#{access}; f = method(:apply); g = f; #{owner}.tap(&g)"],
        ["", "def self.apply(z) = z.#{access}; class << self; alias_method :take, :apply; end; #{owner}.then(&method(:take))"],
        ["", "def self.apply(z) = z.#{access}; def self.pass(z); yield z; end; pass(#{owner}, &method(:apply))"],
        ["", "f = ->(z) { z.#{access} }; #{owner}.then(&f)"],
        ["", "#{owner}.then(&->(z) { z.#{access} })"],
        ["", "#{owner}.then(&lambda { |z| z.#{access} })"],
        ["", "def self.apply(z) = z.#{access}; f = method(:apply); f.call(#{owner})"],
        ["", "f = lambda { |z| z.#{access} }; f.call(#{owner})"],
        ["", "f = ->(z) { z.#{access} }; g = f; g.call(#{owner})"],
        ["", "->(z) { z.#{access} }.call(#{owner})"],
        ["", "def self.apply(z) = z.#{access}; def self.pass(...) = apply(...); pass(#{owner})"],
        ["", "def self.apply(z) = z.#{access}; def self.pass(*) = apply(*); pass(#{owner})"],
        ["", "def self.apply(z:) = z.#{access}; def self.pass(**) = apply(**); pass(z: #{owner})"],
        ["", "def self.apply(z) = z.#{access}; public_send(:apply, #{owner})"],
        ["", "def self.apply(z) = z.#{access}; method(:apply).call(#{owner})"],
        ["", "def self.apply(z) = z.#{access}; method(:apply).to_proc.call(#{owner})"],
        ["", "def self.apply(z) = z.#{access}; class << self; alias pass apply; end; pass(#{owner})"],
        ["", "def self.apply(z) = z.#{access}; def self.owner = #{owner}; apply(owner())"],
        ["", "def self.apply(z) = z.#{access}; def self.pass; apply(yield); end; pass { #{owner} }"],
        ["", "f = ->(z) { z.#{access} }; f.call(#{owner})"],
        ["", "z, other = #{owner}, nil; z.#{access}"],
        ["", "z = choice ? #{owner} : Other; z.#{access}"],
        ["", "#{owner}.then { |z| z.#{access} }"],
        ["run(z: #{owner})", "def self.run(h) = h.fetch(:z).#{access}"],
        ["run(1, z: #{owner})", "def self.run(x, h) = h.fetch(:z).#{access}"],
        ["run(*[0, #{owner}])", "def self.run(x, z) = z.#{access}"],
        ["run(*[0, 1], #{owner})", "def self.run(x, y, z) = z.#{access}"],
        ["run(**{z: #{owner}})", "def self.run(z:) = z.#{access}"],
        ["run(**{z: #{owner}})", "def self.run(h) = h.fetch(:z).#{access}"],
        ["run(**{z: #{owner}})", "def self.run(**opts) = opts[:z].#{access}"],
        ["run(#{owner})", "def self.run(*args) = args.first.#{access}"],
        ["run(#{owner})", "def self.run(*args, z) = z.#{access}"],
        ["run(z: #{owner})", "def self.run(**args) = args.fetch(:z).#{access}"],
        ["run([#{owner}, 1])", "def self.run((z, n)) = z.#{access}"],
        ["", "def self.pass(**k); yield(**k); end; pass(z: #{owner}) { |z:| z.#{access} }"],
        ["", "def self.pass(**k); yield(**k); end; pass(z: #{owner}) { |z: nil| z.#{access} }"],
        ["", "def self.pass(**k); yield(**k); end; pass(z: #{owner}) { |**args| args[:z].#{access} }"],
        ["", "[1].each_with_object(#{owner}) { _2.#{access} }"],
        ["", "{a: #{owner}}.each { _2.#{access} }"],
        ["", "[#{owner}].each { |*arr| arr.first.#{access} }"],
        ["", "[#{owner}].each { |z| z.#{access} }"],
        ["", "[[nil, #{owner}]].each { |(_, z)| z.#{access} }"],
        ["", "[1].each_with_object(#{owner}) { |_, z| z.#{access} }"],
        ["", "for z in [#{owner}]; z.#{access}; end"],
        ["", "case [#{owner}]; in [z]; z.#{access}; end"],
        ["", "case #{owner}; in z; z.#{access}; end"],
        ["", "[#{owner}].reverse_each { |z| z.#{access} }"],
        ["", "[#{owner}].filter_map { _1.#{access} }"],
        ["", "[#{owner}].each_with_object([]) { it.#{access} }"],
        ["", "#{owner} => z; z.#{access}"],
        ["", "@owner = #{owner}; @owner.#{access}"],
        ["", "[#{owner}].each { |z| z.#{access} }"],
        ["module Example; end; Example::Zones = #{owner}", "Example::Zones.#{access}"],
        ["", "def self.run(z = #{owner}) = z.#{access}"],
        ["", "def self.run(z: #{owner}) = z.#{access}"],
        ["", "#{owner}.then { _1.#{access} }"],
        ["", "#{owner}.then { it.#{access} }"],
        ["", "#{owner}.tap { _1.#{access} }"],
        ["", "#{owner}.yield_self { it.#{access} }"],
        ["Change.run(#{owner})", "def self.run(z) = z.#{access}"],
        ["ZONE_CLASS = #{owner}", "ZONE_CLASS.#{access}"],
        ["", "#{owner}.instance_exec { #{access} }"]
      ].each do |source, use|
        texts = { "use.rb" => use, "source.rb" => source }
        assert_equal copy.empty?, !!Sigfactory::Outline.zone_list_write(texts), texts.inspect
      end
    end
  end

  def test_the_callable_can_be_stored_separately_from_its_use
    stores = [
      "h = {}; h[:op] = VALUE; f = h.fetch(:op)",
      "h = {}; h.store(:op, VALUE); f = h[:op]",
      "a = []; a << VALUE; f = a.first",
      "f, other = VALUE, nil",
      "[VALUE] => [f]",
      "for f in [VALUE]; end",
      "def self.run(f, z) = CALL; run(VALUE, TimeZone)",
      "def self.run(f:, z:) = CALL; run(f: VALUE, z: TimeZone)",
      "def self.run(*args); f, z = args; CALL; end; run(VALUE, TimeZone)",
      "[VALUE].each { |f| z = TimeZone; CALL }",
      "class << self; attr_reader :op; end; @op = VALUE; f = op",
      "f = VALUE"
    ]
    calls = ["f.call(z)", "f[z]", "f === z", "f.(z)", "z.then(&f)", "[z].each(&f)"]
    stores.product(calls, ["method(:apply)", "->(v) { v.ACCESS }"], ["", ".dup"]).each do |store, call, value, copy|
      access = "all#{copy}.unshift(Time.utc(2020))"
      source = store.include?("CALL") ? store.sub("CALL", call) : "#{store}; z = TimeZone; #{call}"
      texts = { "apply.rb" => "def self.apply(v) = v.#{access}",
                "call.rb" => source.sub("VALUE", value.sub("ACCESS", access)) }
      [texts, texts.to_a.reverse.to_h].each do |files|
        assert_equal copy.empty?, !!Sigfactory::Outline.zone_list_write(files), files.inspect
      end
    end
  end

  def test_readers_of_the_shared_zone_array
    ["z = ActiveSupport::TimeZone", "z ||= ::ActiveSupport::TimeZone", "Z = TimeZone; z = Z",
     "a = TimeZone; b = a; z = b", "z = (choice ? TimeZone : Other)"].product(["all", "send(:all)", "method(:all).call", "public_send('all')"]).each do |prefix, call|
      refute Sigfactory::Outline.zone_list_safe?("#{prefix}; z.#{call}.unshift(Time.utc(2020))")
      assert Sigfactory::Outline.zone_list_safe?("#{prefix}; z.#{call}.dup.clear")
    end
    assert Sigfactory::Outline.zone_list_safe?("z = Other; f = ->(z) { z.all.size }; f.call(TimeZone); z.all.clear")
    assert Sigfactory::Outline.zone_list_safe?("def one; z = TimeZone; z.all.size; end; def two(z); z.all.clear; end")
    ["TimeZone", "ActiveSupport::TimeZone", "::ActiveSupport::TimeZone", "other || TimeZone"].product([1, 2, 3]).each do |name, depth|
      receiver = "(" * depth + name + ")" * depth
      ["all", "public_send(:all)", "send('all')"].each do |read|
        call = "#{receiver}.#{read}"
        refute Sigfactory::Outline.zone_list_safe?("#{call}.unshift(other)"), call
        assert Sigfactory::Outline.zone_list_safe?("#{call}.map(&:name)"), call
      end
    end
    ["method(:all)", "public_method('all')"].product(["dup", "clone"], ["call", "[]", "==="]).each do |lookup, copy, send|
      bound = "ActiveSupport::TimeZone.#{lookup}"
      refute Sigfactory::Outline.zone_list_safe?("#{bound}.#{copy}.#{send}().unshift(zone)")
      assert Sigfactory::Outline.zone_list_safe?("#{bound}.#{send}().#{copy}.unshift(zone)")
    end
    list = "::ActiveSupport::TimeZone.all"
    ["unshift(other)", "push(other)", "append(other)", "replace([other])", "insert(0, other)",
     "map! { other }", "concat(zones)", "send(:push, other)", "to_a.clear", "each {}.clear"].each do |call|
      refute Sigfactory::Outline.zone_list_safe?("#{list}.#{call}"), call
    end
    ["zones = #{list}; zones << other", "TimeZone.all[0] = other", "take(#{list})", "TimeZone&.all << other",
     "ActiveSupport::TimeZone.\n all << other", "TimeZone::all.replace([])"].each do |text|
      refute Sigfactory::Outline.zone_list_safe?(text), text
    end
    ["map(&:name)", "select(&:ok?)", "sort", "sort_by(&:name)", "dup << other", "size", "empty?", "first", "any?", "find(&:ok?)"].each do |call|
      assert Sigfactory::Outline.zone_list_safe?("#{list}.#{call}"), call
    end
    ["# TimeZone.all << zone", "Order.all", "TimeZone['UTC']", "TimeZone.all_names", "TimeZone.all.map { |z| z.name }"].each do |text|
      assert Sigfactory::Outline.zone_list_safe?(text), text
    end
  end

  def test_a_class_that_every_object_descends_from_writes_on_all_of_them
    %w[Object ::Object BasicObject].each { |name| assert_equal ALL, counted(write("class #{name}")), name }
    assert_equal ALL, counted(write("module Kernel"))
    assert_equal ALL, counted("def shift(value) = VAR = value\n")
    assert_equal ALL, counted("module Shifts\n  def shift(value) = VAR = value\nend\nclass Object\n  include Shifts\nend\n")
  end

  # Time and Rails are objects of Class and Module themselves.
  def test_a_method_of_every_class_writes_on_a_class
    %w[Module Class].each { |name| assert_empty %i[zone application] - counted(write("class #{name}")), name }
    assert_includes counted(write("class Shifts < Module")), :application
  end

  def test_a_class_method_writes_on_its_class
    assert_equal %i[zone], counted("class Time\n  def self.shift(value) = VAR = value\nend\n")
  end

  # The statement names no superclass, which says nothing of the class.
  def test_an_opened_class_of_a_library_keeps_the_librarys_line
    assert_includes counted(write("class ActionController::Base")), :request
    assert_includes counted(write("class ActionController::Metal")), :request
    assert_includes counted(write("module ActionController\n  class Metal")  + "end\n"), :request
    assert_includes counted(write("class ActiveRecord::Base")), :errors
    assert_equal ALL, counted(write("class Hash"))
  end

  # Reflect is not asked about a file that the check leaves out.
  def test_a_class_with_no_superclass_outside_the_check_may_be_anyones
    assert_equal ALL, counted(write("class ActionController::API"), path: "script/shift.rb")
    assert_equal ALL, counted(write("class ActionController::API"), path: "config/initializers/shift.rb")
  end

  def test_a_class_under_a_name_that_a_text_gives_it
    assert_includes counted("Purchase = Order\n#{write("class Purchase")}"), :errors
    assert_includes counted("Purchase, Other = Order, 1\n#{write("class Purchase")}"), :errors
    assert_includes counted("Object.const_set(:Purchase, Order)\n#{write("class Purchase")}"), :errors
    assert_includes counted("module Kept\n  Purchase = ::Order\nend\n#{write("class Kept::Purchase")}"), :errors
  end

  def test_a_class_of_the_apps_own_keeps_its_variables_to_itself
    assert_empty counted(write("class Shelf"))
    assert_empty counted(write("class Shelf < Object"))
    assert_empty counted("Row = Struct.new(:id)\nLIMIT = 3\n#{write("class Shelf")}")
    assert_empty counted("module Racks\n#{write("class Shelf")}end\n")
  end
end
