# frozen_string_literal: true

# A delegate hands its arguments on as they came, so it takes what the
# method it calls takes, and a reader takes none. A method that Rails'
# helper_method writes for the views does the same with the controller's.
require "test_helper"

class DelegateParametersTest < Minitest::Test
  # What stands in Order below, by the method. A nil target gives nil for any
  # argument where `allow_nil` says so. `quantity` is a column of the lines and
  # no class method of theirs, and code puts another body in place of `sku`.
  # Ruby itself may call `length`, and one row says why its rests have no type.
  # A callback gives one customer a `badge` of its own, and an order below has a
  # payer of another class.
  LINES = {
    "email" => "()", "contact_name" => "()", "buyer_email" => "(*untyped, **untyped)", "bills" => "(::Sigfactory::_Needs_to_s count)", "quantity" => "(*untyped, **untyped)", "sku" => "(*untyped, **untyped)", "length" => "(*untyped, **untyped)",
    "payer_name" => "(*untyped, **untyped)", "badge" => "(*untyped, **untyped)", "settings" => "(?top more)", "preferences" => "()"
  }.freeze

  # The same for what helper_method writes for a mailer's views. A mailer below
  # answers `tone` with another def, code gives one mailer a `mark`,
  # another file writes `plain` again, and `action_name` is Rails' own. A
  # template reads them on the class of its view.
  HELPERS = {
    "open?" => "()", "badge_for" => "(::Sigfactory::_Needs_to_s size, ?name: ::Sigfactory::_Needs_to_s)", "till" => "(*top numbers)", "tone" => "(*untyped, **untyped)",
    "mark" => "(*untyped, **untyped)", "plain" => "(*untyped, **untyped)", "action_name" => "(*untyped, **untyped)"
  }.freeze

  # A view asks its `controller`, so a text that may give it another one, or
  # the module of one controller to another's views, settles nothing.
  def test_a_text_that_may_give_a_view_another_controller
    other = ->(text) { Sigfactory::Workspace.other_controller?({ "a.rb" => text }) }
    ["view.assign_controller(Other.new)", "view.controller = Other.new", "view.send(:controller=, Other.new)", "@_controller = other", "self.class.helper(Desk::HelperMethods)", "Class.new(ActionView::Base) { include Desk._helpers }"].each { assert other.(_1), _1 }
    ["controller = Desk.new", "view.controller == other", "helper_method :till", "view.controller.till", "<div data-controller=\"menu\">", "<div class='x' data-controller=<%= name %>>"].each { refute other.(_1), _1 }
  end

  def test_a_delegate_takes_what_the_method_it_calls_takes
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, "config/sigfactory.rb"), "#{File.read(File.join(dir, "config/sigfactory.rb"))}\nSigfactory.infer_types = true\n")
      order = File.join(dir, "app/models/order.rb")
      File.write(order, File.read(order).sub(/^  belongs_to :customer\n/, <<~'RUBY'))
        \0  delegate :email, :preferences, to: :customer
          delegate :name, to: :customer, prefix: :contact
          delegate :email, to: :coupon, prefix: :buyer, allow_nil: true
          delegate :settings, to: :customer
          def settings(more = nil) = super()
          delegate :bills, :quantity, :sku, :length, to: :line_items
          belongs_to :payer, class_name: "Customer", optional: true
          delegate :name, to: :payer, prefix: true
          delegate :badge, to: :customer
      RUBY
      File.write(File.join(dir, "app/models/rush_order.rb"), "class RushOrder < Order\n  belongs_to :payer, class_name: \"Coupon\", optional: true\nend\n")
      customer = File.join(dir, "app/models/customer.rb")
      File.write(customer, "#{File.read(customer)}\nclass Customer\n  def badge(size) = size.to_s\n  after_find { define_singleton_method(:badge) { |*sizes| sizes.join } }\nend\n")
      item = File.join(dir, "app/models/line_item.rb")
      File.write(item, "#{File.read(item)}\nclass LineItem\n  def self.bills(count) = [count.to_s]\n  def self.sku = \"\"\nend\nLineItem.define_singleton_method(:sku) { |x = 1| x }\n")
      mailers = File.join(dir, "app/mailers")
      FileUtils.mkdir_p(File.join(mailers, "concerns"))
      File.write(File.join(mailers, "concerns/staffed.rb"), <<~'RUBY')
        module Staffed
          extend ActiveSupport::Concern
          included { helper_method :open?, :badge_for, :tone, :mark, :plain, :action_name }

          private

          def open? = true
          def badge_for(size, name: nil) = "#{size} #{name}"
          def tone(level) = level.to_s
          def mark(level) = level.to_s
          def plain(level) = level.to_s
        end
      RUBY
      File.write(File.join(mailers, "desk_mailer.rb"), <<~'RUBY')
        class DeskMailer < ActionMailer::Base
          include Staffed
          helper_method :till
          before_action { define_singleton_method(:mark) { |*levels| levels.join } }
          def till(*numbers) = numbers.size
        end
      RUBY
      File.write(File.join(mailers, "late_desk_mailer.rb"), "class LateDeskMailer < DeskMailer\n  def tone(level = 1, *) = level.to_s\nend\n")
      File.write(File.join(dir, "config/initializers/desks.rb"), "Rails.application.config.to_prepare { DeskMailer.define_method(:plain) { |*levels| levels.join } }\n")
      FileUtils.mkdir_p(File.join(dir, "app/views/desk_mailer"))
      File.write(File.join(dir, "app/views/desk_mailer/till.text.erb"), "<%= till(1) if open? %>\n")
      status, out, err = Shop.sigfactory(dir, "rbs")
      assert_equal 0, status, [out, err].join
      text = File.read(File.join(dir, "sig/sigfactory/order.rbs"))
      found = LINES.keys.to_h { |name| [name, text[/def #{name}: (\([^{]*\)) \?\{/, 1]] }
      assert_equal LINES, found
      views = File.read(File.join(dir, "sig/sigfactory/_views.rbs"))[/^class ::Sigfactory::Views::DeskMailer .*?^end$/m].to_s
      [File.read(File.join(dir, "sig/sigfactory/desk_mailer/helper_methods.rbs")), views].each do |text|
        assert_equal HELPERS, HELPERS.keys.to_h { |name| [name, text[/def #{Regexp.escape(name)}: (\([^{]*\)) \?\{/, 1]] }
      end
      assert_match(/def open\?: .* -> bool$/, views)
      %w[tone plain mark].each { |name| assert_match(/def #{name}: .* -> untyped$/, views) }
      rows = JSON.parse(File.read(File.join(dir, ".sigfactory/results.json"))).fetch("parameters").select { _1["owner"] == "::Order" }
      assert_empty rows.map { _1.values_at("method", "parameter") }.tally.select { _2 > 1 }
      kept = LINES.select { _2.start_with?("(*") }.keys
      assert_equal kept.product(%w[* **]).sort, rows.filter_map { _1.values_at("method", "parameter") if _1["reason"].to_s.start_with?("it hands its arguments to") }.sort
    end
  end
end
