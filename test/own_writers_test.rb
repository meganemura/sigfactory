# frozen_string_literal: true

require "test_helper"
require "sigfactory/booted/first_super"

# A model whose attributes go through a method that is not Rails' takes what
# that method takes. Each model below maps the shop's orders and lets
# something else answer for Rails; the calls run in the booted app, and a call
# that runs there must not be refused.
class OwnWritersTest < Minitest::Test
  FOUND = "value.is_a?(Integer) ? Customer.find(value) : value"

  # What each model's class holds, with the calls of CALLS that stay refused.
  MODELS = {
    "Plain" => ["", %w[create new scoped update write typo]],
    "Writer" => ["def customer=(value)\n  super(#{FOUND})\nend", %w[typo]],
    "Included" => ["include FindsCustomer", %w[typo]],
    "Prepended" => ["prepend FindsCustomer", %w[typo]],
    "Defined" => ["define_method(:customer=) { |value| super(#{FOUND}) }", %w[typo]],
    "Assign" => ["def assign_attributes(given)\n  value = given[:customer]\n  super(given.merge(customer: #{FOUND}))\nend", %w[write]],
    "Start" => ["def initialize(given = nil)\n  value = given && given[:customer]\n  given = given.merge(customer: #{FOUND}) if value\n  super\nend", %w[update write]],
    "Create" => ["def self.create!(customer:, **rest)\n  value = customer\n  super(customer: #{FOUND}, **rest)\nend", %w[new update write typo]],
    # What these do changes nothing of what Rails takes.
    "Calm" => ["def initialize(given = nil)\n  @seen = false\n  super\n  @one = 1\nend", %w[create new scoped update write typo]],
    "Noted" => ["def note=(value)\n  super(value.to_s)\nend", %w[create new scoped update write typo]],
    "Reader" => ["include ReadsNote", %w[create new scoped update write typo]]
  }.freeze

  CALLS = {
    "create" => "Way%s.create!(customer: 1, total: 5)",
    "new" => "Way%s.new(customer: 1, total: 5)",
    "scoped" => "Way%s.where(total: 5).create!(customer: 1)",
    "update" => "Way%s.new(customer: Customer.first!, total: 5).update!(customer: 1)",
    "write" => "Way%s.new(total: 5).customer = 1",
    "typo" => "Way%s.new(custmer: 1)"
  }.freeze

  CONCERNS = {
    "app/models/concerns/finds_customer.rb" => "module FindsCustomer\n  def customer=(value)\n    super(#{FOUND})\n  end\nend\n",
    "app/models/concerns/reads_note.rb" => "module ReadsNote\n  def note = 5\nend\n",
    "app/models/way_below.rb" => "class WayBelow < WayIncluded\nend\n",
    "app/models/way_read_below.rb" => "class WayReadBelow < WayReader\nend\n"
  }.freeze

  # What reads a column, with the method a String has not that is refused.
  READS = {
    "WayPlain.new.note.pred" => true,
    "WayReader.new.note.pred" => false,
    "WayReadBelow.new.note.pred" => false
  }.freeze

  def test_a_call_that_a_method_of_the_apps_own_takes_is_not_refused
    Shop.require!(self)
    models = MODELS.transform_values(&:last).merge("Below" => %w[typo])
    lines = models.keys.product(CALLS.keys)
    source = ["class WayCallers", *lines.each_with_index.map { |(model, call), at| "  def c#{at} = (#{format(CALLS.fetch(call), model)})" }]
    source.concat(READS.keys.each_with_index.map { |read, at| "  def r#{at} = #{read}" })
    in_shop("app/models/way_callers.rb" => "#{source.join("\n")}\nend\n") do |dir|
      ran = run_all(dir, lines.size)
      _, _, err = Shop.sigfactory(dir, "rbs")
      assert_empty err
      refused = Shop.sigfactory(dir, "check", "--no-baseline", "app/models/way_callers.rb")[1].scan(/way_callers\.rb:(\d+)/).map { _1.first.to_i - 2 }.uniq

      said = models.to_h { |model, _| [model, CALLS.keys.select { refused.include?(lines.index([model, _1])) }] }
      assert_equal models, said
      assert_empty refused.select { ran[_1] == "ok" }.map { lines[_1] }
      assert_equal READS.values, READS.size.times.map { refused.include?(lines.size + _1) }
      # Ruby runs the reads that are not refused.
      assert_equal READS.values.map { _1 ? "NoMethodError" : "ok" }, ran.drop(lines.size)

      untyped = Shop.sigfactory(dir, "untyped", "--all")[1]
      assert_includes untyped, "ReadsNote defines it, so the type Rails gives it does not hold"
      assert_includes untyped, "FindsCustomer defines it, so the type Rails gives it does not hold"
    end
  end

  # Whether the def hands on what it got before it does anything.
  HANDS_ON = {
    "def initialize(given = nil)\n  super\nend" => true,
    "def initialize(given = nil, &)\n  @one = nil\n  @two = {}\n  super\n  @three = given.to_h\nend" => true,
    "def initialize(...) = super" => true,
    "def initialize(given = nil)\n  one = super\n  one\nend" => true,
    "def initialize(given = {})\n  super(given)\nend" => false,
    "def initialize(given = nil)\n  given = {}\n  super\nend" => false,
    "def initialize(given = nil)\n  @one = given.clear\n  super\nend" => false,
    "def initialize(given = nil)\n  @one = [given.clear]\n  super\nend" => false,
    "def initialize(given = fetch)\n  super\nend" => false,
    "def initialize(given = nil)\n  super if given\nend" => false,
    "def initialize(given = nil)\n  super\nrescue ArgumentError\n  nil\nend" => false,
    "def initialize(given = nil)\nend" => false
  }.freeze

  def test_a_def_that_hands_on_what_it_got
    HANDS_ON.each { |text, expected| assert_equal expected, Sigfactory::FirstSuper.first?(text, "initialize", 1), text }
    refute Sigfactory::FirstSuper.first?("def initialize = super; def initialize = 1", "initialize", 1)
    refute Sigfactory::FirstSuper.first?("def initialize = super", "initialize", 2)
    refute Sigfactory::FirstSuper.first?("def initialize(", "initialize", 1)
  end

  private

  def in_shop(files)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      models = MODELS.to_h do |name, (body, _)|
        ["app/models/way_#{name.downcase}.rb", <<~RUBY]
          class Way#{name} < ApplicationRecord
            self.table_name = "orders"
            attribute :customer_id, Customer::Id.type
            attribute :total, Money::Type.new
            belongs_to :customer
          #{body.gsub(/^(?=.)/, "  ")}
          end
        RUBY
      end
      {**CONCERNS, **models, **files}.each do |path, text|
        FileUtils.mkdir_p(File.dirname(File.join(dir, path)))
        File.write(File.join(dir, path), text)
      end
      yield dir
    end
  end

  # What each method of WayCallers does in the booted app: "ok", or the
  # class of what it raises.
  def run_all(dir, calls)
    Tempfile.create(["calls", ".rb"]) do |script|
      script.write(<<~RUBY)
        Customer.create!(name: "Ann") unless Customer.first
        names = Array.new(#{calls}) { "c\#{_1}" } + Array.new(#{READS.size}) { "r\#{_1}" }
        names.each do |name|
          ActiveRecord::Base.transaction do
            begin
              WayCallers.new.public_send(name)
              puts "RAN ok"
            rescue StandardError => e
              puts "RAN \#{e.class}"
            end
            raise ActiveRecord::Rollback
          end
        end
      RUBY
      script.flush
      output, status = Open3.capture2e(Shop::UNBUNDLED, RbConfig.ruby, "bin/rails", "runner", script.path, chdir: dir, unsetenv_others: true)
      assert status.success?, output
      output.scan(/^RAN (\S+)/).flatten
    end
  end
end
