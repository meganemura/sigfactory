# frozen_string_literal: true

require "test_helper"

# The calls that reach no controller, as the templates command lists them
# for a rename tool, and where the list has to stay empty.
class ApartCallsTest < Minitest::Test
  CONTROLLER = <<~RUBY
    class CouponsController < ActionController::Base
      include Voided

      def update
        @coupon.update(code: "A")
      end
    end
  RUBY
  CONCERN = "module Voided\n  def void = head(:ok)\nend\n"
  SHARED = "module Shared\n  def close = 1\nend\n"
  BOX = <<~RUBY
    class Box
      def run(rows, other)
        rows.each { it.update }
        rows.map { _1.void }
        other.hand { it.update }
        rows.first.update.update
        update
        other.close
      end
    end
  RUBY

  def texts(more = {})
    { "app/controllers/coupons_controller.rb" => CONTROLLER, "app/controllers/concerns/voided.rb" => CONCERN, "app/models/box.rb" => BOX }.merge(more)
  end

  def reach(texts) = Sigfactory::ControllerReach.new(texts, [])

  def apart?(line, more = {})
    all = texts("app/models/one.rb" => "class One\n  def go(row, rows, key, env = nil) = #{line}\nend\n").merge(more)
    reach = reach(all)
    found = Sigfactory::ApartCalls.in_text(all.fetch("app/models/one.rb"), Set["update"]) { reach.apart?("app/models/one.rb", _1) }
    !found.empty? && !Sigfactory::ApartCalls.held(["::CouponsController"], reach.leaks, ->(one, other) { one == other }).empty?
  end

  def test_a_block_with_no_named_parameter_counts_only_where_an_iterator_of_rubys_runs_it
    assert apart?("rows.each { it.update }")
    assert apart?("rows.map { _1.update }")
    refute apart?("row.hand { it.update }")
    refute apart?("row.hand { _1.update }")
    refute apart?("-> { it.update }")
  end

  def test_a_record_that_active_record_hands_a_block_is_no_controller
    assert apart?("Order.find_each { |one| one.update }")
    assert apart?("Order.after_create { |one| one.update }")
    assert apart?("Order.after_update_commit { |one| one.update }")
    # Active Model gives the macros of validation to any class.
    refute apart?("Order.before_validation { |one| one.update }")
    refute apart?("Order.after_print { |one| one.update }")
    # A name with a body of the app's own, or macros of that name on another class.
    { "Order.find_each { |one| one.update }" => ["def self.find_each = yield(new)", "define_method(:find_each) { 1 }", "alias_method :find_each, :each"],
      "Order.after_create { |one| one.update }" => ["def self.after_create(&run) = run.call(new)", "extend ActiveModel::Callbacks\ndefine_model_callbacks :create"] }.each do |line, bodies|
      bodies.each { |body| refute apart?(line, "app/models/two.rb" => "class Two\n#{body}\nend\n"), body }
    end
  end

  def test_the_definition_of_a_table_is_no_controller
    %w[create_table change_table create_join_table].each do |name|
      assert apart?("#{name}(:orders) { |t| t.update }"), name
      refute apart?("#{name}(:orders) { |t| t.update }", "app/models/two.rb" => "class Two\n  def #{name}(*) = yield(CouponsController.new)\nend\n"), name
    end
    refute apart?("make_table(:orders) { |t| t.update }")
  end

  def test_what_the_whole_rack_env_holds_is_held
    assert apart?('env["order"].update')
    assert apart?('row.env.fetch("order").update')
    assert apart?("Rails.env.update")
    ["env.values.last.update", "env.each { |_, x| x.update }", "env[key].update", "row.env.values.last.update", "(e = env; e.values.last.update)", "keep(env).update"].each do |line|
      refute apart?(line, "app/models/two.rb" => "class Two\n  def keep(all) = all.values.last\nend\n"), line
    end
  end

  def test_two_calls_of_a_name_at_one_place_both_have_to_be_apart
    found = Sigfactory::ApartCalls.in_text("row.update.update\nself.update.update\né = 1; é.update\n", Set["update"]) { !_1.is_a?(Prism::SelfNode) }

    assert_equal({ "update" => [[1, 0], [3, 7]] }, found)
  end

  def test_a_leak_takes_the_owners_that_it_may_reach
    related = ->(one, other) { one == other || one == "::Base" }

    assert_equal ["::B"], Sigfactory::ApartCalls.held(["::A", "::B"], Set["::A"], related)
    assert_empty Sigfactory::ApartCalls.held(["::A", "::B"], Set["::Base"], related)
    assert_empty Sigfactory::ApartCalls.held(["::A", "::B"], Set["*"], related)
  end

  def test_a_loader_that_may_build_any_class_is_named
    clean = { "lib/a.rb" => "YAML.safe_load(text)\nMarshal.dump(row)\n" }

    assert_nil Sigfactory::ApartCalls.loading(clean, "config/a.yml" => "a: YAML\n")
    ["YAML.unsafe_load(text)", "YAML.load_stream(text)", "Marshal.load(text)", "YAML.safe_load(text, permitted_classes: [Box])\nclass Box; end"].each do |line|
      assert_equal "lib/tasks/b.rake", Sigfactory::ApartCalls.loading(clean.merge("lib/tasks/b.rake" => line), {}), line
    end
    assert_equal "config/b.yml", Sigfactory::ApartCalls.loading(clean, "config/b.yml" => "--- !ruby/object:Box {}\n")
    assert_equal "app/views/a.slim", Sigfactory::ApartCalls.loading(clean, "app/views/a.slim" => "= Marshal.load(x)\n")
  end

  # The whole way: the booted app says which modules only controllers hold.
  def test_the_templates_command_lists_them
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      # A file whose path no text settles counts as code from outside.
      File.write(File.join(dir, "bin/run_one"), "#!/usr/bin/env ruby\nload ARGV.first\n")
      { **texts, "app/models/concerns/shared.rb" => SHARED, "app/models/shelf_box.rb" => "class ShelfBox\n  include Shared\nend\n" }.each do |path, text|
        text = text.sub("include Voided", "include Voided\n  include Shared") if path.end_with?("coupons_controller.rb")
        FileUtils.mkdir_p(File.dirname(File.join(dir, path)))
        File.write(File.join(dir, path), text)
      end
      assert_equal 0, Shop.sigfactory(dir, "templates", "tmp/compiled").first
      apart = JSON.parse(File.read(File.join(dir, "tmp/compiled/templates.json"))).fetch("apart")

      assert_equal Digest::SHA256.file(File.join(dir, "app/models/box.rb")).hexdigest, apart.fetch("read").fetch("app/models/box.rb")
      row = apart.fetch("rows").first
      assert_includes row.fetch("owners"), "::CouponsController"
      assert_includes row.fetch("owners"), "::Voided"
      refute_includes row.fetch("owners"), "::Shared", "a class that is no controller holds it"
      assert_equal [Sigfactory::ControllerReach::PREMISE, Sigfactory::ClosedWorld::OUTSIDE, Sigfactory::GivenNames::PREMISE].join("; "), row.fetch("assumes")
      assert apart.fetch("read").key?("Gemfile"), "a rename tool asks for every Ruby file"
      assert_equal [[3, 16], [6, 4]], row.fetch("calls").fetch("update").fetch("app/models/box.rb")
      assert_equal [[4, 15]], row.fetch("calls").fetch("void").fetch("app/models/box.rb")
      refute row.fetch("calls").key?("close")

      File.write(File.join(dir, "lib/tasks/load.rake"), "task(:read) { YAML.unsafe_load(ARGF.read) }\n") if FileUtils.mkdir_p(File.join(dir, "lib/tasks"))
      assert_equal 0, Shop.sigfactory(dir, "templates", "tmp/compiled").first
      assert_empty JSON.parse(File.read(File.join(dir, "tmp/compiled/templates.json"))).fetch("apart").fetch("rows")
    end
  end
end
