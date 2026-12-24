# frozen_string_literal: true

require "test_helper"

# sigfactory check in a booted shop, on tests that hold only where a reader
# is not nil without naming it alone (ReaderTests): a method of the model
# whose body says so, or a safe navigation from the reader.
class ReaderTestsShopTest < Minitest::Test
  # Each def is kept or refused as its name says.
  ORDER = <<~'RUBY'
  def placed? = placed_at.present?

  def dropped? = coupon.present? && forget

  def forget = (self.coupon = nil; true)

  def recent
    placed? && placed_at.future?
  end

  def label
    return unless coupon&.percent
    coupon.code
  end

  def told
    if coupon&.percent && note
      <<~TEXT
        #{coupon.code}
      TEXT
    end
  end

  def modified
    coupon.code if coupon&.percent
  end

  def modified_by_the_rest
    coupon.code if note && coupon&.percent
  end

  def modified_too_late
    (self.coupon = nil; coupon.code) if coupon&.percent
  end

  def kept_with_another_test
    if coupon&.percent
      proc { if customer&.name then coupon.code end }
    end
  end

  def tested_in_the_block
    if note
      proc { if coupon&.percent then coupon.code end }
    end
  end

  def shipped? = placed_at.present?

  def named_by_an_enum
    shipped? && placed_at.future?
  end

  def changed
    return unless coupon&.percent
    self.coupon = nil
    coupon.code
  end

  def written_by_the_test
    return unless dropped?
    coupon.code
  end

  def ensured
    return unless coupon&.percent
  ensure
    coupon.code
  end

  def branched
    return unless coupon&.percent if note
    coupon.code
  end

  def later
    return unless coupon&.percent
    proc { coupon.code }
  end

  def denied
    return if coupon&.percent
    coupon.code
  end

  def answered_by_nil
    return unless coupon&.percent.nil?
    coupon.code
  end

  def a_local(placed_at)
    return unless placed?
    self.placed_at.future?
  end
  RUBY

  # Each reads a local after a test of what `&.` gave from it.
  LOCALS = <<~'RUBY'
  def compared
    order = Order.find_by(note: "x")
    return unless order&.status == "paid"
    order.id
  end

  def present
    order = Order.find_by(note: "x")
    order.id if order&.note.present?
  end

  def blank
    order = Order.find_by(note: "x")
    return if note.nil? || order&.note.blank?
    order.id
  end

  def chained
    order = Order.find_by(note: "x")
    order.coupon.code if order&.coupon&.code == "x"
  end

  def listed
    order = Order.find_by(note: "x")
    order.id if %w[open paid].include?(order&.status)
  end

  def tried
    order = Order.find_by(note: "x")
    order.id if order.try(:coupon)
  end

  def chosen
    order = Order.find_by(note: "x")
    case order&.status
    when "open", "paid" then order.id
    end
  end

  def chosen_and_tested
    order = Order.find_by(note: "x")
    other = Order.find_by(note: "y")
    case order&.status
    when "open" then other&.note.present? && order.id && other.id
    end
  end

  def misspelled
    order = Order.find_by(note: "x")
    order.nmae if order&.note.present?
  end

  def unlike
    order = Order.find_by(note: "x")
    return unless order&.status != "paid"
    order.id
  end

  def without
    order = Order.find_by(note: "x")
    order.id if order&.note.blank?
  end

  def either
    order = Order.find_by(note: "x")
    order.id if order&.note.present? || note
  end

  def otherwise
    order = Order.find_by(note: "x")
    case order&.status
    when "open" then 1
    else order.id
    end
  end

  def chosen_nil
    order = Order.find_by(note: "x")
    case order&.status
    when "open", nil then order.id
    end
  end

  def anew
    order = Order.find_by(note: "x")
    return unless order&.note.present?
    order = Order.find_by(note: "y")
    order.id
  end

  def negated_word
    order = Order.find_by(note: "x")
    return if not order&.note.present?
    order.id
  end

  def no_parentheses
    order = Order.find_by(note: "x")
    order.id if %w[open paid].include? order&.status
  end

  def untold
    order = Order.find_by(note: "x")
    order.id if order&.note == note
  end
  RUBY

  def test_which_tests_of_a_local_keep_a_read
    assert_equal %w[misspelled unlike without either otherwise chosen_nil anew negated_word no_parentheses untold], refused(LOCALS)
  end

  # The nil of the order was all the checker spoke of there.
  def test_what_stands_behind_the_nil_is_reported
    defs = <<~'RUBY'
    def behind
      order = Order.find_by(note: "x")
      order.note.nmae if order&.note.present?
    end

    def held
      order = Order.find_by(note: "x")
      return unless order&.persisted?
      code = order.coupon
      code.nmae
    end

    def fine
      order = Order.find_by(note: "x")
      order.id.to_s if order&.note.present?
    end
    RUBY
    assert_equal ["order.note.nmae if order&.note.present?", "code.nmae"], lines(defs)
  end

  # The app's own `present?` for every object may answer on a nil.
  def test_a_replaced_answer_keeps_the_refusal
    assert_equal %w[present], refused(LOCALS[/  def present.*?^  end\n/m] || LOCALS[/^def present\n.*?^end\n/m], "module Loud\n  def present? = true\nend\n")
  end
  def test_which_tests_keep_a_read
    assert_equal %w[modified_too_late kept_with_another_test named_by_an_enum changed written_by_the_test ensured branched later denied answered_by_nil a_local], refused(ORDER)
  end

  # `nil.to_s` is an empty text, and a segment of the path never is.
  ACTIONS = <<~'RUBY'
  def by_segment
    order = Order.find_by(note: "x")
    order.id if order&.coupon&.code.to_s == params[:name]
  end

  def by_segment_and_its_reader
    order = Order.find_by(note: "x")
    order.coupon.code if order&.coupon&.code.to_s == params[:name]
  end

  def by_segment_first
    order = Order.find_by(note: "x")
    return if params["name"] != order&.note.to_s
    order.id
  end

  def by_another_key
    order = Order.find_by(note: "x")
    order.id if order&.note.to_s == params[:note]
  end

  def by_a_part_of_it
    order = Order.find_by(note: "x")
    order.id if order&.note.to_s == params[:name].strip
  end

  def by_an_open_segment
    order = Order.find_by(note: "x")
    order.id if order&.note.to_s == params[:name]
  end

  def unlike_a_segment
    order = Order.find_by(note: "x")
    order.id if order&.note.to_s != params[:name]
  end
  RUBY

  def test_a_segment_of_the_path_is_no_nil
    assert_equal %w[by_another_key by_a_part_of_it by_an_open_segment unlike_a_segment], refused_actions(ACTIONS)
  end

  # The names of the actions in which the command refuses a nil, each in a
  # controller of its own, since one params class speaks for all the actions
  # of a controller.
  def refused_actions(defs)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      actions = defs.scan(/^def (\w+)\n.*?^end\n/m).flatten.zip(defs.scan(/^def \w+\n.*?^end\n/m))
      actions.each do |name, text|
        path = File.join(dir, "app/controllers/#{name}_controller.rb")
        FileUtils.mkdir_p(File.dirname(path))
        File.write(path, "class #{name.split("_").map(&:capitalize).join}Controller < ActionController::Base\n#{text.gsub(/^(?=.)/, "  ")}end\n")
      end
      drawn = actions.map { |name,| "  get \"/#{name}/:name\", to: \"#{name}##{name}\"#{", constraints: { name: /.*/ }" if name.include?("open")}\n" }
      File.write(File.join(dir, "config/routes.rb"), "Rails.application.routes.draw do\n#{drawn.join}end\n")
      _, out, err = Shop.sigfactory(dir, "check", *actions.map { |name,| "app/controllers/#{name}_controller.rb" })
      assert_includes out + err, "controller"
      actions.map(&:first).select { |name| out.lines.any? { _1.include?("/#{name}_controller.rb:") && _1.include?("nil") } }
    end
  end

  private

  # The names of the defs of the text, added to Order, in which the command
  # refuses a nil or a misspelled name.
  def refused(defs, beside = nil) = said(defs, beside) { |lines, line| lines[0, line].reverse.find { _1.start_with?("  def ") }&.[](/def ([a-z_?]+)/, 1) }

  def lines(defs) = said(defs, nil) { |lines, line| lines.fetch(line - 1).strip }

  def said(defs, beside)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      path = File.join(dir, "app/models/order.rb")
      text = File.read(path)
      File.write(path, text.sub(/^end\n\z/) { "\n#{defs.gsub(/^(?=.)/, "  ")}end\n" })
      File.write(File.join(dir, "app/models/loud.rb"), beside) if beside
      _, out, err = Shop.sigfactory(dir, "check", "app/models/order.rb")
      lines = File.read(path).lines
      found = out.lines.grep(/nil|nmae/).filter_map { |line| yield(lines, line[/:(\d+):/, 1].to_i) }
      assert_includes out + err, "order.rb"
      found.uniq
    end
  end
end
