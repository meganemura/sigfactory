# frozen_string_literal: true

require_relative "test_helper"

# Where a text runs a class method of a model in the scope of a relation it
# grouped, and where it does not.
class GroupedScopesTest < Minitest::Test
  MODEL = <<~RUBY
    class Order < ApplicationRecord
      scope :late, -> { where(late: true) }
      def self.total = count
      class << self
        def pending = where(status: "pending").count
      end
      def self.by_status = group(:status)
    end
  RUBY

  def runs(code, more = {})
    Sigfactory::GroupedScopes.found({ "app/models/order.rb" => MODEL, "app/models/report.rb" => "class Report\n#{code}\nend\n", **more })
  end

  # What a branch asks is not what the method gives.
  def test_a_method_that_only_tests_a_grouped_relation_gives_none
    asks = ["if Order.group(:status).any?\n  Order.all\nend", "unless (rows = Order.group(:status))\n  Order.all\nend", "case Order.group(:status)\nwhen nil then Order.all\nend"]
    asks.each { |body| assert_nil runs("def held\n#{body}\nend\ndef a = held.total"), body }
    assert_equal "app/models/report.rb", runs("def held\nif @few\n  Order.group(:status)\nend\nend\ndef a = held.total")
  end

  def test_resetting_a_group_immediately_before_merge
    start = "def report; r = Order.all; h = Hash.new; h.store(:group, [:status]); "
    finish = "r.merge!(h); r.count; end"
    ["h.clear", "h.delete(:group)", "h.store(:group, [])", "h[:group] = []"].each do |reset|
      assert_nil runs(start + reset + "; " + finish)
      assert runs(start + reset + " if condition; " + finish)
      assert runs(start + reset + "; h.update(group: :status); " + finish)
    end
    assert runs(start + "h.delete(:other); " + finish)
  end

  def test_hash_updates_with_a_conflict_block_or_an_explicit_reset
    start = "def report; r = Order.all; h = {group: :status}; "
    finish = "; r.merge!(h); r.count; end"
    ["h.replace({})", "h.update(group: [])", "h.update({group: :status}, {group: []})",
     "h.clear; n = h.size", "h.delete(:group); n = h.size"].each do |reset|
      assert_nil runs(start + reset + finish), reset
    end
    assert runs(start + "h.update({group: []}, {group: :status})" + finish)
    assert runs(start.sub(":status", "[]") + "h.update(group: []) { [:status] }" + finish)
    assert runs(start + "h.update(group: []) { |key, old, new_value| old }" + finish)
  end

  def test_a_nested_hash_does_not_change_a_top_level_constructor
    other = "module Z; class Hash; end; end"
    code = "r = Hash.new; r.merge!(group: :status); r.count"
    assert_nil Sigfactory::GroupedScopes.found({"a.rb" => other + "; " + code})
    assert_nil Sigfactory::GroupedScopes.found({"a.rb" => other, "b.rb" => code})
    assert Sigfactory::GroupedScopes.found({"a.rb" => other, "b.rb" => "module Z; #{code}; end"})
    assert Sigfactory::GroupedScopes.found({"a.rb" => "Hash = Factory; " + code})
  end

  def test_a_helper_only_called_with_literal_hashes_can_return_options
    helper = "def tag(labels); labels.merge!(group: :staff); labels; end; "
    assert_nil runs(helper + "def labels = tag({})")
    assert runs(helper + "def labels = Order.all.merge!(tag({}))")
    assert runs(helper + "def labels = tag(Order.all)")
    assert runs(helper + "def labels = tag({}); def more = send(:tag, Order.all)")
    assert runs(helper + "def labels = tag({}); def more = tag(other)")
    assert runs(helper)
  end

  def test_keyword_rest_updates_are_hash_updates_until_a_relation_uses_them
    assert_nil runs("def tags(**h); h.merge!(group: :staff); end")
    assert_nil runs("def tags(**h); x = h; x.merge!(group: :staff); end")
    assert_nil runs("def tags(**h); h.dup.merge!(group: :staff); end")
    assert runs("def tags(**h); h.merge!(group: :staff); Order.all.merge!(h); end")
    assert runs("def tags(**h); h = Order.all; h.merge!(group: :staff); end")
    assert runs("def tags(h = {}); h.merge!(group: :staff); end")
    assert runs("def tags(**h); Order.all.merge!(tags(group: :staff)); h.merge!(group: :staff); end")
  end

  def test_a_single_local_assignment_names_the_affected_model
    models = %w[Customer Order].map { Struct.new(:name).new(_1) }
    affected = {}
    source = "def count; rows = Order.all; rows.merge!(group: :status); end"
    assert_nil Sigfactory::GroupedScopes.found({ "report.rb" => source }, models, affected)
    assert_equal({ "a grouped scope:Order" => "report.rb" }, affected)
    affected.clear
    helper = "def options = {group: :status}\n" + source.sub("group: :status", "options")
    assert_nil Sigfactory::GroupedScopes.found({"report.rb" => helper}, models, affected)
    assert_equal({"a grouped scope:Order" => "report.rb"}, affected)
    copy = "def count; rows = Order.all; h = {}; x = h.dup; x.merge!(group: :status); rows.merge!(x); end"
    affected.clear
    assert_nil Sigfactory::GroupedScopes.found({ "report.rb" => copy }, models, affected)
    assert_equal({ "a grouped scope:Order" => "report.rb" }, affected)
    ["{}.merge(group: :status)", "{group: :status}.freeze", "{group: :status}.compact",
     "[[:group, :status]].to_h", "ok ? {group: :status} : {}", "Hash.new.merge!(group: :status).freeze"].each do |options|
      affected.clear
      report = source.sub("group: :status", options)
      assert_nil Sigfactory::GroupedScopes.found({ "report.rb" => report }, models, affected), options
      assert_equal({ "a grouped scope:Order" => "report.rb" }, affected)
    end
    ["class Report; Order = Customer; end", "Report::Order = Customer", "Report.const_set(:Order, Customer)", "def Order.all = Customer.all"].each do |other|
      assert_equal "report.rb", Sigfactory::GroupedScopes.found({ "report.rb" => source, "other.rb" => other }, models), other
    end
    picked = source.sub("group: :status", "[Order.group(:status)].first")
    assert_equal "report.rb", Sigfactory::GroupedScopes.found({ "report.rb" => picked }, models)
    ambiguous = source.sub("rows =", "rows = Customer.all; rows =")
    assert_equal "report.rb", Sigfactory::GroupedScopes.found({ "report.rb" => ambiguous }, models)
  end

  def test_options_mutated_through_a_local_alias
    start = "def report; h = {}; x = h; y = x; y.merge!(group: :status); "
    assert_nil runs(start + "Order.all.count; end")
    %w[h x y].each do |name|
      assert runs(start + "r.merge!(#{name}); r.count; end"), name
    end
    assert_nil runs(start.sub("x = h", "x = h.dup") + "r.merge!(h); r.count; end")
    assert runs(start.sub("h = {}", "h = Order.all") + "h.count; end")
  end

  def test_alternative_hash_literals_are_still_options
    body = "def report; h = {}; h = {limit: 3} if limited; h.merge!(group: :status); Order.all.count; end"
    assert_nil runs(body)
    assert runs(body.sub("Order.all.count", "r.merge!(h); r.count"))
    assert runs(body.sub("{limit: 3}", "Order.all"))
    assert runs(body.sub("def report; h = {};", "def report(h);"))
    assert runs(body.sub("h = {};", "h = Order.all;"))
  end

  def test_rebinding_an_alias_does_not_modify_the_previous_hash
    report = "def report; r = Order.all; BODY; r.merge!(h); r.count; end"
    ["h = {}; a = h; a = {}; a[:group] = :status", "h = {}; a = h; h = {}; a[:group] = :status",
     "h = {}; a = h; a.update(group: :status); a.clear", "h = {group: :status}; a = h; a.clear"].each do |body|
      assert_nil runs(report.sub("BODY", body)), body
    end
    ["h = {}; a = h; a = {} if ok; a[:group] = :status", "h = {}; a = h; a.update(group: :status); a.clear if ok",
     "h = {group: :status}; a = h; a = {}; a.clear"].each do |body|
      assert runs(report.sub("BODY", body)), body
    end
  end

  def test_a_local_can_hold_the_group_array
    report = "def report; h = {group: []}; BODY; r.merge!(h); r.count; end"
    ["a = h[:group]; a << :status", "a = h.fetch(:group); b = a; b.push(:status)",
     "a = h[:group]; b = a; a = []; b << :status", "a = h[:group]; a[0] = :status"].each do |body|
      assert runs(report.sub("BODY", body)), body
    end
    ["a = h[:group].dup; a << :status", "a = h[:group]; b = a.dup; b << :status",
     "a = h[:group]; a.concat([])"].each do |body|
      assert_nil runs(report.sub("BODY", body)), body
    end
  end

  def test_a_local_hash_constant_can_return_a_relation
    code = "Hash = ->(model) { model.all }; def tally; rows = Hash[Order]; rows.merge!([Order.group(:status)].first); rows.count; end"
    assert runs(code)
    assert runs(code.sub("Hash = ->(model) { model.all }", "Hash, other = ->(model) { model.all }, nil"))
    assert runs(code.sub("Hash = ->(model) { model.all }", "const_set(:Hash, ->(model) { model.all })"))
    assert_nil runs("module N; class Hash; end; r = ::Hash.new; r.merge!(group: :status); end")
    assert runs("module N; class Hash; def self.new = Order.all; end; r = Hash.new; r.merge!(group: :status); end")
    assert_nil runs("Hash = ->(model) { model.all }; def tally; h = {}; h.merge!(group: :status); end")
  end

  def test_indexing_values_preserves_hash_insertion_order
    report = "def report; h = {group: [], order: []}; a = h.valuesREAD; a << :id; r.merge!(h); end"
    ["[0]", ".at(0)", ".fetch(0)", "[-2]"].each { |read| assert runs(report.sub("READ", read)), read }
    ["[1]", ".at(1)", ".fetch(1)", "[-1]"].each { |read| assert_nil runs(report.sub("READ", read)), read }
  end

  def test_a_computed_key_can_be_the_only_group_in_the_application
    code = "def report; r = Order.all; r.merge!({('gr' + 'oup').to_sym => :id}); r.count; end"
    assert Sigfactory::GroupedScopes.found({"report.rb" => code})
  end

  def test_options_from_branches_pairs_and_value_arrays
    ["h = true ? {group: :id} : {}", "h = ok ? {} : {group: :id}", "h = [[:group, :id]].to_h",
     "h = {('gr' + 'oup').to_sym => :id}", "h = {group: []}; h.values.first << :id"].each do |step|
      assert runs("def report; r = Order.all; #{step}; r.merge!(h); r.count; end"), step
    end
    ["h = false ? {group: :id} : {}", "h = [[:group, :id], [:group, []]].to_h",
     "h = {('or' + 'der').to_sym => :id}", "h = {order: [], group: []}; h.values.first << :id"].each do |step|
      assert_nil runs("def report; r = Order.all; #{step}; r.merge!(h); r.count; end"), step
    end
  end

  def test_negative_group_indexes_are_bounded_before_array_lookup
    report = "def report; h = {group: []}; h.values_at(:group)[INDEX] << :status; r.merge!(h); end"
    assert runs(report.sub("INDEX", "-1"))
    assert_nil runs(report.sub("INDEX", "-999999999999999999999999"))
  end

  def test_extending_or_clearing_an_empty_group
    report = "def report; h = {group: []}; a = h[:group]; BODY; r.merge!(h); r.count; end"
    ["a.fill(:status, 0, 1)", "a.fill(:status, 0..1)", "a.fill(0, 1) { :status }",
     "a.push(:status); a.clear if ok", "a = [] if ok; a << :status"].each do |body|
      assert runs(report.sub("BODY", body)), body
    end
    ["a.fill(:status)", "a.fill(:status, 0)", "a.fill(:status, 0, 0)",
     "a = []; a << :status", "a.push(:status); a.clear"].each do |body|
      assert_nil runs(report.sub("BODY", body)), body
    end
  end

  def test_indifferent_options_can_reach_a_relation_as_symbols
    start = "def report; h = {}.with_indifferent_access; h.merge!(group: :status); "
    assert_nil runs(start + "Order.all.count; end")
    assert runs(start + "r.merge!(h.symbolize_keys); end")
    assert runs('def report; h = {"group" => :status}.with_indifferent_access; r.merge!(h.symbolize_keys); end')
    assert runs("def report; h = Order.all; h.merge!(group: :status); h.count; end")
  end

  def test_only_an_unconditional_assignment_discards_the_group
    source = "def report(r); h = {group: :status}; h = {} if true; r.merge!(h); end"
    assert_nil runs(source)
    assert_nil runs(source.sub("if true", "unless false"))
    assert runs(source.sub("true", "false"))
    assert runs(source.sub("true", "condition"))
  end

  def test_group_arrays_selected_through_hash_helpers
    report = "def report; h = {group: [], other: []}; a = READ; a << :status; r.merge!(h); end"
    ["h.dig(:group)", "h.values_at(:group).first", "h.values_at(:other, :group).last",
     "h.values_at(:other, :group)[1]"].each do |read|
      assert runs(report.sub("READ", read)), read
      assert runs(report.sub("a = READ; a", read)), read
    end
    ["h.dig(:group).dup", "h.values_at(:other, :group).first", "h.values_at(:group).first(1)",
     "h.values_at(:group, :other)[1]"].each do |read|
      assert_nil runs(report.sub("READ", read)), read
    end
  end

  def test_a_hash_conversion_only_groups_a_relation_that_receives_the_options
    %w[deep_dup clone to_h to_hash itself stringify_keys].each do |name|
      start = "def report; h = {}.#{name}; h.merge!(group: :status); "
      assert_nil runs(start + "Order.all.count; end"), name
      assert runs(start + "r.merge!(h); end"), name
    end
    start = "def report; h = {}; "
    assert runs(start + "h.to_h.merge!(group: :status); r.merge!(h); end")
    assert runs(start + "x = h.to_h; x.merge!(group: :status); r.merge!(h); end")
    assert_nil runs(start + "x = h.deep_dup; x.merge!(group: :status); r.merge!(h); end")
    assert runs('def report; h = {group: []}; h.clone[:group] << :status; r.merge!(h); end')
    assert_nil runs('def report; h = {group: []}; h.deep_dup[:group] << :status; r.merge!(h); end')
  end

  def test_only_merging_helper_options_into_a_relation_can_group_it
    start = "def opts = {group: :status}\ndef report; h = {}; h.merge!(opts); "
    assert_nil runs(start + "Order.all.count; end")
    assert runs(start + "r.merge!(h); r.count; end")
  end

  def test_hash_conversions_can_keep_the_group_array

    report = 'def report; h = {group: []}; b = h.COPY; b[:group] << :status; r.merge!(h); end'
    ['dup.to_h', 'to_h.dup', 'to_h { |k,v| [k,v] }'].each do |copy|
      assert runs(report.sub('COPY', copy)), copy
    end
    ['deep_dup.to_h', 'to_h { |k,v| [k,v.dup] }'].each do |copy|
      assert_nil runs(report.sub('COPY', copy)), copy
    end
  end

  def test_a_shallow_copy_shares_the_group_array

    source = "def rows(r); h = {group: []}; x = h.dup; x[:group] << :status; r.merge!(h); end"
    assert runs(source)
    assert runs(source.sub("x[:group] << :status", "h[:group].push(:status)"))
    %w[concat([:status]) replace([:status]) append(:status) insert(0,:status)].each do |update|
      changed = source.sub("x[:group] << :status", "x.fetch(:group).#{update}")
      assert runs(changed), update
      assert runs(changed.sub("r.merge!(h)", "r.merge!(x)")), update
      assert_nil runs(changed.sub("h.dup", "h.deep_dup")), update
    end
    assert_nil runs(source.sub("x[:group] << :status", "x.fetch(:group).concat([])"))
    assert_nil runs(source.sub("h.dup", "h.deep_dup"))
    assert_nil runs(source.sub("x[:group] << :status", "x[:group] = [:status]"))
    assert_nil runs(source.sub("x[:group] << :status", "x[:group].push"))
  end

  def test_hash_constructors_affect_only_the_relations_that_use_them
    %w[update replace].each do |mutation|
      start = "def report(r); h = Hash.new; h.#{mutation}(group: :status); "
      assert runs(start + "r.merge!(h); end")
      assert_nil runs(start + "r.count; end")
      assert runs("def report(r); r.merge!(Hash.new.#{mutation}(group: :status)); end")
    end
    assert runs("def report(r); h = Hash.new; h.store(:group, :status); r.merge!(h); end")
    assert_nil runs("def report(r); h = Hash.new([]); h[:group] << :status; r.merge!(h); end")
    assert runs("def report(r); h = Hash.new([]); h[:group] = []; h[:group] << :status; r.merge!(h); end")
    assert runs("def report(r); h = Hash.new { |hash, k| hash[k] = [] }; h[:group] << :status; r.merge!(h); end")
    assert runs("def report(r); h = Hash.new; h[:group] ||= []; h[:group] << :status; r.merge!(h); end")
    ["Hash.new", "::Hash.new", "Hash[]", "Hash.new.dup"].each do |hash|
      assert_nil runs("def options; #{hash}.merge!(group: :status); end"), hash
      assert_nil runs("def options; h = #{hash}; h.merge!(group: :status); h; end"), hash
      assert runs("def report(r); h = #{hash}; h.merge!(group: :status); r.merge!(h); r.count; end"), hash
      assert runs("def report(r); r.merge!(#{hash}.merge!(group: :status)); r.count; end"), hash
      helper = "def options; h = #{hash}; h.merge!(group: :status); h; end"
      assert runs(helper + "; def report(r); r.merge!(options); r.count; end"), hash
      assert runs(helper.sub("; h; end", "; return h; end") + "; def report(r); r.merge!(options); end"), hash
      assert_nil runs(helper + "; def report(r); options; r.count; end"), hash
    end
  end

  def test_only_the_hash_copy_receives_the_group
    source = "def rows; r = Order.all; h = {}; x = h.dup; x.merge!(group: :status); r.merge!(h); r.count; end"
    assert_nil runs(source)
    assert runs(source.sub("r.merge!(h)", "r.merge!(x)"))
    ["x.public_send(:merge!, group: :status)", "x[:group] = :status"].each do |update|
      changed = source.sub("x.merge!(group: :status)", update)
      assert_nil runs(changed)
      assert runs(changed.sub("r.merge!(h)", "r.merge!(x)"))
    end
    assert_nil runs(source.sub("x = h.dup; x.merge!", "h.dup.merge!"))
    assert runs("def rows(r); h = {}; r.merge!(h.dup.merge!(group: :status)); end")
    assert runs("def rows(r); h = {group: :status}; r.merge!(h.dup); end")
  end

  def test_a_copy_only_reaches_a_calculation_through_its_use
    copy = "def options(defaults); opts = defaults.dup; opts.merge!(group: :status); end"
    assert_nil runs(copy)
    assert runs(copy.sub("defaults.dup", "Order.all.dup"))
    assert runs(copy.sub("group: :status", "[Order.group(:status)].first"))
    assert runs(copy + "; def read = options(Order.all).count")
    assert runs(copy + "; def read = send(:options, Order.all).size")
    assert runs(copy.sub("; end", "; opts.count; end"))
  end

  def test_merge_options_can_group_the_receiving_relation
    [
      "rows.merge!(group: :status)",
      "rows.merge!({ group: [:status] })",
      "rows.merge!(Hash[group: :status])",
      "rows.merge!({}.merge({}, {group: :status}))",
      "rows.merge!({group: :status}.compact)",
      "rows.merge!({group: :status}.freeze)",
      "rows.merge!({limit: 3}.merge(group: :status))",
      "options = { group: :status }; rows.public_send(:merge!, options)",
      "options = { group: :status }; rows.merge!(**options)"
    ].each do |call|
      body = "def a(rows); #{call}; rows.count; end"
      assert_equal "app/models/report.rb", runs(body), call
      assert_nil runs(body.sub("group:", "order:")), call
    end
    assert runs("def a(rows); rows.merge!(Hash[[[:group, :status]]]); end")
    assert_nil runs("def a(rows); rows.merge!(Hash[[[:limit, 1]]]); end")
    assert_nil runs("def a; options = {}; options.merge!(group: :status); end")
    assert runs("def a(rows); options = {}; options.merge!(group: :status); rows.merge!(options); end")
    assert runs("def a(rows); rows.merge!(Hash[:limit, 1, :group, :status]); end")
    assert_nil runs("def a(rows); rows.merge!(Hash[:order, :status]); end")
    assert_nil runs("def a(rows); rows.merge!({group: :status}.merge(group: [])); end")
    assert_nil runs("def a(rows); rows.merge!(group: []); end")
    assert_nil runs("def a(rows); rows.merge!(where: { group: :status }); end")
  end

  def test_grouped_relations_taken_from_arrays
    %w[first last fetch(0) at(0) sample pop shift dig(0) [0] take].each do |pick|
      read = pick == "[0]" ? "groups[0]" : "groups.#{pick}"
      ["lines.merge!(chosen)", "lines.public_send(:merge!, chosen)"].each do |merge|
        body = "def a(lines); groups = [Order.by_status]; chosen = #{read}; #{merge}; end"
        assert runs(body), body
        assert_nil runs(body.sub("Order.by_status", "Order.all")), body
      end
    end
    assert_nil runs("def a(lines); groups = [Order.by_status]; lines.merge!(groups.first.to_h); end")
  end

  def test_a_class_method_called_on_a_grouped_relation_is_found
    [
      "def a = Order.group(:status).total",
      "def a = Order.where(id: 1).regroup(:status).order(:id).pending",
      "def a = Order.group(:status).late",
      "def a = Order.by_status.total",
      "def a = Order.where(id: 1).merge(Order.group(:status)).total",
      "def a\n  orders = Order.group(:status)\n  orders = orders.limit(3) if @few\n  orders.total\nend",
      "def a = @orders = Order.group(:status)\ndef b = @orders.total",
      "def a\n  orders = Order.all\n  orders.merge!(Order.group(:status))\n  orders.count\nend",
      "def a = (@few ? Order.group(:status) : Order.all).total",
      "def orders\n  return Order.group(:status) if @few\n  Order.all\nend\ndef b = orders.total"
    ].each { |code| assert_equal "app/models/report.rb", runs(code), code }
  end

  def test_a_read_ends_the_group_and_a_name_holds_in_its_own_def
    [
      "def a = Order.group(:status).count",
      "def a = Order.group(:status).count.total",
      "def a = Order.where(id: 1).total",
      "def a = Order.all.merge!(Order.order(:id)).count",
      "def a = Order.group(:status).map { Order.total }",
      "def a\n  orders = Order.group(:status)\n  orders.to_a\nend\ndef b(orders) = orders.total"
    ].each { |code| assert_nil runs(code), code }
  end

  def test_a_text_with_no_class_method_or_no_group_holds_none
    assert_nil Sigfactory::GroupedScopes.found({ "a.rb" => "Order.group(:status).total" })
    assert_nil Sigfactory::GroupedScopes.found({ "a.rb" => MODEL.lines.grep_v(/by_status/).join })
  end

  def test_a_method_of_a_concerns_class_methods_counts
    concern = "module Countable\n  extend ActiveSupport::Concern\n  class_methods do\n    def entries_now = count\n  end\nend\n"
    assert_equal "app/models/report.rb", runs("def a = Order.group(:status).entries_now", "app/models/countable.rb" => concern)
  end
end
