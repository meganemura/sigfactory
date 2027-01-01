# frozen_string_literal: true

require_relative "test_helper"
require_relative "../lib/sigfactory/rails/mutable_enums"

class MutableEnumsTest < Minitest::Test
  def changed(source)
    model = Struct.new(:enums).new(%w[status role].map { Struct.new(:attribute).new(_1) })
    Sigfactory::MutableEnums.found({ "report.rb" => source }, [model])
  end

  def test_a_shared_default_can_change_before_the_next_record
    model = Struct.new(:name, :superclass, :enums)
    enums = [Struct.new(:attribute).new("status")]
    models = [model.new("Ticket", "ApplicationRecord", enums), model.new("Pass", "Ticket", enums),
              model.new("Order", "ApplicationRecord", enums)]
    source = 'class Ticket; enum :status, {paid: "P"}, default: (D = +"paid"); end'
    texts = {"ticket.rb" => source, "switch.rb" => 'Ticket::D.replace("other")'}
    expected = %w[Ticket Pass].map { Sigfactory::MutableEnums::KEY + _1 + "#status" }
    assert_equal expected, Sigfactory::MutableEnums.found(texts, models).keys
    ['Ticket::D[0] = "x"', 'x = Ticket::D; y = x; y.replace("other")'].each do |write|
      assert_equal expected, Sigfactory::MutableEnums.found(texts.merge("switch.rb" => write), models).keys
    end
    ['!Ticket::D', 'x = Ticket::D.dup; x.clear', 'def a; x = Ticket::D; end; def b(x); x.clear; end'].each do |other|
      assert_empty Sigfactory::MutableEnums.found(texts.merge("switch.rb" => other), models)
    end
    assert_empty Sigfactory::MutableEnums.found(texts.merge("switch.rb" => 'Ticket::D.dup.clear'), models)
    assert_empty Sigfactory::MutableEnums.found(texts.merge("ticket.rb" => source.sub('(D = +"paid")', ':paid')), models)
  end

  def test_a_local_string_method_does_not_change_a_record
    source = 'class Log; def status = +"busy"; def reset = status.clear; end'
    assert_empty changed(source)
    [%q{"busy"}, %q{"busy".dup}, %q{"busy".clone}].each do |literal|
      assert_empty changed(source.sub('+"busy"', literal))
    end
    assert_empty changed(source.sub("status.clear", "self.status.clear"))
    assert_equal 1, changed(source.sub("status.clear", "order.status.clear")).size
    assert_equal 1, changed(source.sub('+"busy"', 'order.status')).size
    assert_equal 1, changed(source.sub("status.clear", "order.instance_exec { status.clear }")).size
  end

  def test_a_block_can_change_a_local_default
    model = Struct.new(:name, :superclass, :enums).new("Ticket", "ApplicationRecord", [Struct.new(:attribute).new("status")])
    code = 'class Ticket; d = +"paid"; enum :status, {paid: "P"}, default: d; CHANGE = -> { d.replace("other") }; end'
    check = ->(source) { Sigfactory::MutableEnums.found({"ticket.rb" => source}, [model]) }
    assert_equal 1, check.call(code).size
    assert_equal 1, check.call(code.sub('+"paid"', '+"P"')).size
    assert_equal 1, check.call(code.sub("d.replace", "copy = d; copy.replace")).size
    assert_empty check.call(code.sub("default: d", "default: d.dup"))
    assert_empty check.call(code.sub("CHANGE = -> { d.replace(\"other\") }", "def write(d); d.clear; end"))
  end

  def test_default_aliases_can_cross_between_constants_and_locals
    model = Struct.new(:name, :superclass, :enums).new("Ticket", "ApplicationRecord", [Struct.new(:attribute).new("status")])
    %w[D d].product(%w[X x]).each do |source, target|
      code = %(class Ticket; #{source} = +"paid"; #{target} = #{source}; enum :status, {paid: "P"}, default: #{target}; #{source}.clear; end)
      check = ->(text) { Sigfactory::MutableEnums.found({"ticket.rb" => text}, [model]) }
      assert_equal 1, check.call(code).size, code
      assert_empty check.call(code.sub("= #{source};", "= #{source}.dup;")), code
    end
  end

  def test_namespaced_strings_must_be_distinct_before_ignoring_a_write
    model = Struct.new(:name, :superclass, :enums).new("Ticket", "ApplicationRecord", [Struct.new(:attribute).new("status")])
    code = 'module Other; D = +"paid"; end; class Ticket; D = +"paid"; enum :status, {paid: "P"}, default: D; Other::D.clear; end'
    check = ->(text) { Sigfactory::MutableEnums.found({"ticket.rb" => text}, [model]) }
    assert_empty check.call(code)
    assert_equal 1, check.call(code.sub("Other::D.clear", "D.clear")).size
    assert_equal 1, check.call(code.sub("default: D", "default: Other::D")).size
    assert_equal 1, check.call(code.sub('Ticket; D = +"paid"', "Ticket; D = Other::D")).size
    assert_equal 1, check.call(code.sub("Other::D.clear", "Ticket::D.clear")).size
    assert_equal 1, check.call(code.sub("Other::D.clear", "Other::D = D; Other::D.clear")).size
  end

  def test_independent_classes_can_name_their_defaults_alike
    model = Struct.new(:name, :superclass, :enums).new("Ticket", "ApplicationRecord", [Struct.new(:attribute).new("status")])
    sources = {"a.rb" => 'class Ticket; D = +"paid"; enum :status, {paid: "P"}, default: D; end',
               "b.rb" => 'class Other; D = +"paid"; D.clear; end'}
    assert_empty Sigfactory::MutableEnums.found(sources, [model])
    sources["b.rb"] = sources["b.rb"].sub("D.clear", "Ticket::D.clear")
    assert_equal 1, Sigfactory::MutableEnums.found(sources, [model]).size
  end

  def test_mutating_a_yielded_default_keeps_the_identity_of_the_argument
    model = Struct.new(:name, :superclass, :enums).new("Ticket", "ApplicationRecord", [Struct.new(:attribute).new("status")])
    code = 'class Ticket; D = +"paid"; enum :status, {paid: "P"}, default: D; BODY; end'
    check = ->(body) { Sigfactory::MutableEnums.found({"ticket.rb" => code.sub("BODY", body)}, [model]) }
    ['[D].each', 'D.tap', 'D.then', 'D.yield_self'].each do |source|
      assert_equal 1, check.call(source + ' { |x| x.replace("other") }').size
      assert_empty check.call(source.sub("D", "D.dup") + ' { |x| x.replace("other") }')
    end
    assert_equal 1, check.call('D.tap { _1.clear }').size
    assert_equal 1, check.call('D.tap { x = it; x.clear }').size
    assert_equal 1, check.call('D.tap { |v| (+"paid").tap { v.clear } }').size
    assert_empty check.call('D.tap { |v| (+"paid").tap { |v| v.clear } }')
    assert_empty check.call('it = +"paid"; D.tap { it.clear }')
    ['[D].each', 'D.tap', 'D.then'].each do |source|
      assert_equal 1, check.call(source + ' { it.replace("other") }').size
      assert_empty check.call(source.sub("D", "D.dup") + ' { it.replace("other") }')
    end
    assert_empty check.call('D.tap { D.dup.then { it.clear } }')
    assert_equal 1, check.call('D.dup.tap { D.then { it.clear } }').size
    assert_equal 1, check.call('D.tap { |x| y = x; y.clear }').size
    assert_empty check.call('D.tap { |x| x.size }; D.dup.tap { |x| x.clear }')
  end

  def test_a_constant_alias_can_be_rebound_or_shadowed
    model = Struct.new(:name, :superclass, :enums).new("Ticket", "ApplicationRecord", [Struct.new(:attribute).new("status")])
    code = 'class Ticket; D = +"paid"; enum :status, {paid: "P"}, default: D; x = D; BODY; end'
    check = ->(body) { Sigfactory::MutableEnums.found({"ticket.rb" => code.sub("BODY", body)}, [model]) }
    assert_empty check.call('x = +"paid"; x.clear')
    assert_empty check.call('[+"paid"].each { |x| x.clear }')
    assert_equal 1, check.call('[+"paid"].each { |y| x.clear }').size
    assert_equal 1, check.call('[D].each { |x| x.clear }').size
    assert_equal 1, check.call('x = +"paid" if ok; x.clear').size
    assert_equal 1, check.call('x.clear; x = +"paid"').size
  end

  def test_only_a_mutation_of_the_original_local_changes_a_label
    code = 'def label; s = Order.first!.status; s = +"waiting"; s.clear; end'
    assert_empty changed(code)
    assert_empty changed(code.sub('s = +"waiting"; s.clear', '[+"waiting"].each { |s| s.clear }'))
    assert_equal 1, changed(code.sub('s = +"waiting";', 's = +"waiting" if ok;')).size
    assert_equal 1, changed(code.sub('s = +"waiting";', 's = order.status;')).size
    assert_equal 1, changed(code.sub('s = +"waiting"; s.clear', 't = s; s = +"waiting"; t.clear')).size
  end

  def test_negation_is_not_a_mutation
    assert_empty changed("!Order.first!.status")
    assert_empty changed("not Order.first!.status")
    assert_equal 1, changed("Order.first!.status.upcase!").size
  end

  def test_a_helper_reader_can_expose_a_private_string
    code = 'class Banner; attr_reader :status; def initialize; @status = +"busy"; end; def reset = status.clear; end'
    assert_empty changed(code)
    assert_equal 1, changed(code.sub('+"busy"', "Order.first!.status")).size
    assert_equal 1, changed(code.sub("attr_reader", "attr_accessor")).size
    assert_equal 1, changed(code.sub("def reset", "def status = Order.first!.status; def reset")).size
    assert_equal 1, changed(code.sub("def reset", "def install(row); @status = row.status; end; def reset")).size
    assert_equal 1, changed(code + "; class Child < Banner; def status = Order.first!.status; end").size
  end

  def test_a_helper_can_store_its_own_string
    code = 'class Banner; def initialize; @status = +"busy"; end; def status = @status; def reset = status.clear; end'
    assert_empty changed(code)
    assert_equal 1, changed(code.sub('+"busy"', "Order.first!.status")).size
    assert_equal 1, changed(code.sub("def reset", "def set(row); @status = row.status; end; def reset")).size
    assert_equal 1, changed(code.sub("def reset", "def set(row); @status, x = row.status, nil; end; def reset")).size
    assert_equal 1, changed(code + "; class Banner; def install(row); @status = row.status; end; end").size
  end

  def test_a_single_use_helper_local_has_its_own_label
    code = 'class Banner; def status = +"busy"; end; class Report; def reset; b = Banner.new; b.status.clear; end; end'
    assert_empty changed(code)
    assert_equal 1, changed(code.sub("Banner.new", "Order.first!")).size
    assert_equal 1, changed(code.sub("b.status", "b = Order.first! if ok; b.status")).size
    assert_equal 1, changed(code.sub("b.status", "install(b); b.status")).size
  end

  def test_anonymous_struct_readers_keep_their_own_strings
    code = 'def reset; message = Struct.new(:id, :status).new(1, +"busy"); message.status.clear; end'
    assert_empty changed(code)
    assert_empty changed('Struct.new(:status).new(+"busy").status.clear')
    assert_equal 1, changed(code.sub('+"busy"', 'order.status')).size
    assert_equal 1, changed(code.sub('1, +"busy"', '*values, +"busy"')).size
    assert_equal 1, changed(code.sub(').new', ') { def status = order.status }.new')).size
    assert_equal 1, changed("Struct = Other; " + code).size
    assert_equal 1, changed("const_set(:Struct, Other); " + code).size
    assert_empty changed("# A Struct, built with positions\n" + code)
    assert_equal 1, changed(code.sub("message.status", "publish(message); message.status")).size
  end

  def test_a_new_helper_has_its_own_label
    code = 'class Banner; def status = +"busy"; end; class Report; def reset = Banner.new.status.clear; end'
    assert_empty changed(code)
    assert_equal 1, changed(code.sub("Banner.new", "Order.new")).size
    assert_equal 1, changed(code.sub("def status", "def self.new = Order.first!; def status")).size
    assert_equal 1, changed(code.sub("def status", "def initialize; install; end; def status")).size
    assert_equal 1, changed(code + "; class Banner; def status = order.status; end").size
    assert_equal 1, changed(code.sub("class Report;", "class Report; Banner = Order;")).size
    assert_equal 1, changed(code + "; Banner.define_singleton_method(:new) { order }").size
    assert_equal 1, changed(code + "; ::Banner.define_singleton_method(:new) { order }").size
    assert_equal 1, changed(code.sub("def reset", "def other = order.status.clear; def reset")).size
  end

  def test_an_inherited_mutation_can_call_a_different_reader
    parent = 'class Presenter; def status = +"fresh"; def update_label = status.replace("other"); end'
    child = 'class Forwarding < ::Presenter; def status = @record.status; end'
    model = Struct.new(:enums).new([Struct.new(:attribute).new("status")])
    assert_empty changed(parent)
    assert_empty changed(parent + "; class Presenter; include Helper; end")
    assert_equal 1, changed(parent + "; class Presenter; prepend Helper; end").size
    assert_equal 1, changed(parent + "; class Presenter; def status = @record.status; end").size
    assert_equal 1, changed(parent.sub("class Presenter;", "class Presenter; prepend Helper;")).size
    assert_equal 1, changed(parent + "\n" + child).size
    files = { "presenter.rb" => parent, "forwarding.rb" => child }
    assert_equal({ "mutable enum status" => "presenter.rb" }, Sigfactory::MutableEnums.found(files, [model]))
  end

  def test_values_at_shares_the_label_but_a_deep_copy_of_attributes_does_not
    assert_equal 1, changed('s = o.values_at(:status).first; s.clear').size
    assert_equal 1, changed('o.values_at(:id, "status").last.clear').size
    assert_equal 1, changed("o.dup.status.clear").size
    assert_empty changed('o.attributes.deep_dup["status"].clear')
    assert_empty changed("o.values_at(:status).clear")
    assert_empty changed("o.status.dup.clear")
  end

  def test_shallow_query_copies_keep_references_to_the_labels
    ["rows.pluck(:id, :status).dup.first.last", "rows.pick(:id, :status).dup.last",
     "rows.pluck(:status).dup.first", "row.status_change.dup.last"].each do |read|
      assert_equal 1, changed("#{read}.clear").size, read
      assert_empty changed("#{read}.dup.clear"), read
      assert_empty changed("#{read.sub('.dup', '.deep_dup')}.clear"), read
    end
    assert_equal 1, changed("xs = rows.pluck(:id, :status).dup; xs.first.last.clear").size
    assert_empty changed("rows.pick(:status).dup.clear")
  end

  def test_a_hash_lookup_returned_after_mutation_does_not_escape_before_it
    assert_equal 1, changed('h = {status: +"paid"}; row.status = (s = h[:status]); h[:status].clear').size
    %w[fetch(:status) dig(:status) [](:status)].each do |lookup|
      code = %(def clear_label; labels = {status: +"busy"}; label = labels.#{lookup}; labels.#{lookup}.clear; label; end)
      assert_empty changed(code)
      assert_equal 1, changed(code.sub('+"busy"', "Order.first!.status")).size
      assert_equal 1, changed(code.sub("; labels.#{lookup}.clear", "; row.status = label; labels.#{lookup}.clear")).size
      assert_equal 1, changed(code.sub("; labels.#{lookup}.clear", "; Order.new(status: label); labels.#{lookup}.clear")).size
    end
  end

  def test_only_direct_mutations_can_precede_an_escape
    code = 'def clean; h = {status: +" busy "}; h[:status].strip!; RESULT; end'
    ['h.to_json', 'return h', 'h.keys.join', 'dump(h)'].each do |result|
      assert_empty changed(code.sub("RESULT", result))
      assert_equal 1, changed(code.sub("RESULT", result).sub("h[:status]", "Order.new(h); h[:status]")).size
    end
    assert_equal 1, changed('def clean; h = {status: +"paid"}; f = -> { h[:status].clear }; Order.new(h).tap { f.call }; end').size
    assert_equal 1, changed('def clean; h = {status: +"paid"}; Order.new(h); h[:status].clear; end').size
  end

  def test_inspecting_the_hash_after_a_mutation_does_not_share_its_values
    %w[size length empty? keys values].each do |finish|
      code = %(def clean; h = {status: +" busy "}; h.fetch(:status).strip!; h.#{finish}; end)
      assert_empty changed(code)
      assert_equal 1, changed(code.sub("h.fetch", "Order.new(h); h.fetch")).size
      assert_equal 1, changed(code.sub('+" busy "', 'order.status')).size
    end
  end

  def test_a_frozen_result_does_not_escape_before_the_mutation
    %w[freeze dup clone to_h to_hash itself].each do |finish|
      code = %(def clean; h = {status: +" busy "}; h.fetch(:status).strip!; h.#{finish}; end)
      assert_empty changed(code)
      assert_equal 1, changed(code.sub("h.fetch", "Order.new(h); h.fetch")).size
      assert_equal 1, changed(code.sub('+" busy "', 'order.status')).size
    end
  end

  def test_a_mixed_hash_can_share_its_string_with_a_record
    source = 'labels = {status: +"paid", code: 200}; labels[:status].clear'
    assert_empty changed(source)
    assert_empty changed(source.sub("200", "response.code"))
    assert_equal 1, changed(source.sub('+"paid"', 'o.status')).size
    assert_equal 1, changed(source.sub("; ", "; o.status = labels[:status]; ")).size
    assert_equal 1, changed(source.sub("; ", "; Order.new(status: labels[:status]); ")).size
  end

  def test_hash_values_passed_through_expressions
    source = 'h = {status: "paid"}; o.status = VALUE; h[:status].replace("other")'
    ["(h.fetch(:status))", 'h[:status] || "pending"', 'true ? h[:status] : "pending"',
     "case x; when 1 then h[:status]; end", "case x; in 1 then h[:status]; end",
     "h[:status].tap {}", "h[:status].then { |v| v }", "h[:status].yield_self { _1 }",
     "h[:status].to_s", "begin h[:status] end", "begin other rescue h[:status] end",
     'ok ? "pending" : h[:status]', "unless ok then h[:status] end"].each do |value|
      assert_equal 1, changed(source.sub("VALUE", value)).size, value
    end
    assert_empty changed(source.sub("VALUE", "(h[:status]).dup"))
    ["then { |v| next v if v; v.dup }", "then { |v| break v if v; v.clone }"].each do |call|
      assert_equal 1, changed(source.sub("VALUE", "h[:status].#{call}")).size, call
    end
    ["then { |v| v.dup }", "then { |v| (v.dup) }", "then(&:dup)", 'then { "paid" }', "tap { |v| break v.dup }"].each do |call|
      assert_empty changed(source.sub("VALUE", "h[:status].#{call}")), call
    end
    assert_equal 1, changed("(ok ? o.status : other).clear").size
  end

  def test_block_exits_can_return_a_different_string
    source = 'h = {status: "paid"}; o.status = "pending".VALUE; h[:status].clear'
    ["tap { break h[:status] }", "tap { break h[:status] if ok }",
     "then { next h[:status] }", "then { break h[:status] }",
     "then { next h[:status] if ok; other }"].each do |call|
      assert_equal 1, changed(source.sub("VALUE", call)).size, call
    end
    ["tap { next h[:status] }", "tap { loop { break h[:status] } }"].each do |call|
      assert_empty changed(source.sub("VALUE", call)), call
    end
  end

  def test_a_loop_can_return_a_shared_string
    source = 'h = {status: "paid"}; o.status = VALUE; h[:status].clear'
    loop_body = "while true; break h[:status]; end"
    [loop_body, "until false; break h[:status]; end", "for i in [1]; break h[:status]; end",
     %Q{"pending".then { #{loop_body} }}].each do |expr|
      assert_equal 1, changed(source.sub("VALUE", "(#{expr})")).size, expr
    end
    [%Q{"pending".tap { #{loop_body} }}, %Q{"pending".then { #{loop_body}; "paid" }},
     "while true; break h[:status].dup; end"].each do |expr|
      assert_empty changed(source.sub("VALUE", "(#{expr})")), expr
    end
  end

  def test_query_elements_survive_array_operations
    [
      "r.pluck(:id, :status).dig(0, 1)", "r.pluck(:id, :status).flatten.last",
      "r.pluck(:status).compact.first", "r.pluck(:status).first(1).first",
      "r.pick(:id, :status).dig(1)", 'o.attributes.dig("status")',
      "o.values_at(:status).compact.first", "r.pluck(:status)[0, 1].first"
    ].each { |read| assert_equal 1, changed("#{read}.clear").size, read }
    [
      'o.attributes.deep_dup.dig("status")', "r.pluck(:status).first(1)",
      "r.pluck(:id, :status).dig(0)", "r.pluck(:id, :status).flatten(0).last",
      "r.pluck(:status)[0..1]", "r.pluck(:status).compact"
    ].each { |read| assert_empty changed("#{read}.clear"), read }
  end

  def test_mutating_an_item_is_different_from_mutating_a_container
    [
      "fields = {}; fields[:status] = row.status; fields[:status].clear",
      'xs = rows.pluck(:status); xs.first.clear',
      'rows.pluck(:id, :status).first.last.clear',
      'rows.pick(:id, :status).last.clear',
      'pair = row.status_change; pair.last.clear'
    ].each { |source| assert_equal({ "mutable enum status" => "report.rb" }, changed(source), source) }
    [
      'xs = rows.pluck(:status); xs.clear',
      's = row.status; s[0].clear',
      'row[:status][0].clear',
      'def labels; fields = { status: +"busy" }; fields[:status].clear; fields; end',
      'fields = { status: +"busy" }; fields[:status].clear; fields',
      'fields = { status: +"busy" }; fields.fetch(:status).clear; fields[:status]',
      'fields = { status: +"busy" }; fields[:status].clear'
    ].each { |source| assert_empty changed(source), source }
  end

  def test_strings_held_by_records_and_dirty_tracking
    [
      'row.status&.replace("other")',
      'name = row.status; name << "x"',
      'row.status_change&.last&.clear',
      'row.saved_change_to_status[1].upcase!',
      'name = +"paid"; row[:status] = name; name.clear',
      'name = +"paid"; Order.new(status: name); name.replace("other")',
      'name = +"paid"; row.update!("status" => name); name.clear',
      'name = +"paid"; other = name; row.status = other; name.replace("other")'
    ].each do |source|
      assert_equal({ "mutable enum status" => "report.rb" }, changed(source), source)
    end
  end

  def test_each_indirect_reader_can_expose_the_string_on_its_own
    %w[row.status.to_s row.status.to_str (+row.status) String(row.status) Kernel.String(row.status)
       String.try_convert(row.status) ::String.try_convert(row.status)].each do |read|
      assert_equal 1, changed("#{read}.clear").size
      assert_empty changed("#{read}.dup.clear")
    end
    ['row[:status]', 'row.read_attribute(:status)', 'row.attributes["status"]',
     'row.status_change.at(1)', 'rows.pick(:status)', 'rows.pluck(:status).first'].each do |read|
      assert_equal({ "mutable enum status" => "report.rb" }, changed("#{read}.replace(\"other\")"), read)
    end
    assert_empty changed("rows.pluck(:status).clear")
  end

  def test_a_local_in_another_method_is_a_different_string
    assert_empty changed("def a(row); value = row.status; end; def b(value); value.clear; end")
  end

  def test_copying_and_reading_do_not_change_the_enum
    %w[row.status[0] row.status[0,2] row.status.first row.status.last].each do |slice|
      assert_empty changed("#{slice}.clear"), slice
    end
    assert_equal({ "mutable enum status" => "report.rb" }, changed("row.status.itself.clear"))
    assert_empty changed('name = +"paid"; log(status: name); name.clear')
    ['row.status&.dup&.clear', 'row.status = "paid"', 'other.clear; row.status', 'row.status&.upcase'].each do |source|
      assert_empty changed(source), source
    end
  end
end
