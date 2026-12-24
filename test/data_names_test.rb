# frozen_string_literal: true

require_relative "test_helper"

class DataNamesTest < Minitest::Test
  # The names of a text that something may still call, with the text read
  # beside others that may define a method.
  def left(text, others = {})
    texts = { "a.rb" => text, **others }
    names = Sigfactory::Parameters.names_in("a.rb", text, data: true)
    found = Sigfactory::DataNames.settled(names, Sigfactory::DataNames.lost(names, texts))
    found.select { %w[symbol string].include?(_1.how) }.map { _1.name.to_s }
  end

  def test_a_key_of_a_lookup_names_no_method
    assert_empty left("params[:period]")
    assert_empty left("params.require(:boost).permit(:content, tags: [:name])")
    assert_empty left("params.fetch(:page)")
    assert_empty left(%(row["body"].dig("html", "text")))
    assert_empty left(%(ENV["RACK_ENV"]))
    assert_empty left("flash[:notice]")
  end

  # A reader that asks a text for a word reads it so.
  def test_a_text_without_its_data
    text = "test \"close é\" do # close it\n  Order.any_instance.expects(:close)\n  order.close(params[:page])\nend\nafter_save :close\nclass A\n  after_save :close\nend\n"
    blank = Sigfactory::DataNames.blanked({ "a.rb" => text, "b.yml" => "# close\n" }, { "a.rb" => text })
    assert_equal "test #{" " * 10} do #{" " * 10}\n  Order.any_instance.expects(#{" " * 6})\n  order.close(params[     ])\nend\nafter_save :close\nclass A\n  after_save :close\nend\n", blank["a.rb"]
    assert_equal "# close\n", blank["b.yml"]
    assert_includes Sigfactory::DataNames.blanked({ "a.rb" => text }, { "a.rb" => text, "b.rb" => "class Object\n  def expects(name) = send(name)\nend\n" })["a.rb"], "expects(:close)"
  end

  # The second argument of fetch is a value that the call may give back.
  def test_what_a_lookup_may_give_back_is_still_a_name
    assert_equal %w[close], left("send_it(params.fetch(:how, :close))")
    assert_equal %w[close], left("params[:how] || :close")
    assert_equal %w[close], left("Hooks[:close]")
    assert_equal %w[close], left("queue.delete(:close)")
    assert_equal %w[close], left("params[*list, :close]")
  end

  # A method object answers `[]` too, and what it holds may be send.
  def test_a_text_that_holds_send_itself_keeps_every_key_a_name
    assert_equal %w[send close], left("run = method(:send)\nrun[:close, order]")
    assert_equal %w[send close], left("run = method('send')\nrun[:close, order]")
    assert_equal %w[send_file], left("run = method(:send_file)\nrun[:close, order]")
    assert_equal %w[close], left("params[:close]", "b.rb" => "method(:send)")
    assert_empty left("params.fetch(:close)", "b.rb" => "method(:send)")
    assert_equal %w[send close], left(":send.to_proc[order, :close]")
    assert_empty left(%(click_on "send"\nparams[:close])) - %w[send]
    assert_equal %w[send close], left(%(run = method(["send"].first)\nrun[:close, order]))
    assert_empty left("order.send(:x) if form['method']") - %w[x]
  end

  def test_the_words_of_a_test_name_no_method
    assert_empty left(%(describe "link_post" do\n  it "close" do\n    expect(close).to eq("done")\n    expect(page).to include("note")\n  end\nend))
    assert_empty left(%(test "payload" do\n  assert_equal "post", form["method"]\nend))
    assert_empty left(%(allow(user).to receive(:avatar).and_return(1)\nUser.stubs(:find_by_token).returns(nil)\nWebMock.stub_request(:post, url)))
    # `describe :close` and `its(:close)` may be read as a method's name.
    assert_equal %w[close close], left("describe(:close) { }\nits(:close) { }")
  end

  def test_a_stand_in_that_holds_the_method_may_run_it
    assert_equal %w[close], left("allow(order).to receive(:close).and_wrap_original { |method| method.call(1) }")
  end

  def test_an_option_that_is_compared_or_written_out_names_no_method
    assert_empty left("before_action only: %i[create destroy]")
    assert_equal %w[close], left("before_action :close, except: :index")
    assert_empty left("allow_guests only: :index")
    assert_empty left("validates on: :create")
    assert_empty left(%(form_tag(url, class: "link_post", method: :delete)))
    assert_empty left("render formats: :html, status: :created")
    assert_empty left("render :edit")
    assert_empty left("resources only: :index, param: :token")
    # Any other option may take the name of a method.
    assert_equal %w[close], left("rescue_from with: :close")
    assert_equal %w[close], left("has_many before_add: :close")
    assert_equal %w[close], left("keep method: :close")
  end

  def test_a_name_that_a_line_defines_is_no_call_of_it
    assert_empty left("attr_reader :period\nLine = Data.define(:sku, :price)")
    assert_empty left("create_table :orders do |t|\n  t.string :query, null: false\n  t.index [:query, :note]\nend\nadd_index :orders, :token")
    # Only the table's own lines.
    assert_equal %w[close], left("create_table :orders do |t|\n  hook.string :close\nend")
    assert_equal %w[token], left("config.other_parameters += %i[token]")
    assert_empty left("config.filter_parameters += %i[token]")
  end

  # The lists speak of the methods of the libraries.
  def test_a_method_of_the_app_with_the_name_takes_the_claim_away
    assert_equal %w[close], left(%(test "close"), "b.rb" => "module Helper\n  def test(name) = Runner.add(name)\nend\n")
    assert_equal %w[close], left(%(test "close"), "b.rb" => "class Suite\n  %i[test].each { |name| define_method(name) { |x| x } }\nend\n")
    assert_equal %w[close], left("params.require(:close)", "b.rb" => "class A\n  attr_accessor :params\nend\n").uniq
    assert_empty left(%(test "close"), "b.rb" => "class A\n  prepend Outside\nend\n")
  end

  # A name comes out of these calls only as a value, and a macro that takes a
  # value may name any method.
  def test_a_macro_that_takes_names_from_a_value_opens_every_method
    loose = ->(text) { Sigfactory::Parameters.names_in("a.rb", text, data: true).any? { _1.how == "loose" && _1.name.nil? } }

    assert loose.("delegate(*Line.members, to: :line)")
    assert loose.("helper_method(*attr_reader(:close))")
    assert loose.("delegate(name, to: :line)")
    refute loose.("delegate :sku, :price, to: :line")
    refute loose.("delegate(*%i[sku price], to: :line)")
  end

  def test_a_text_read_without_the_lists_keeps_every_name
    names = Sigfactory::Parameters.names_in("a.rb", "params[:period]")
    assert_equal [["symbol", "period"]], names.map { [_1.how, _1.name] }
  end

  # The names of a text that a library runs with no argument at most.
  def bare(text, others = {}, related = {})
    text = "class Page\n#{text}\nend" unless text.start_with?("class")
    texts = { "a.rb" => text, **others }
    names = Sigfactory::Parameters.names_in("a.rb", text, data: true)
    found = Sigfactory::DataNames.settled(names, Sigfactory::DataNames.lost(names, texts, related))
    found.select { %w[symbol string].include?(_1.how) }.map { [_1.name.to_s, _1.passes] }
  end

  def test_a_macro_that_makes_or_runs_the_method_hands_it_no_argument
    assert_equal [["user", 0], ["request", 0]], bare("class Current\n  attribute :user, :request\nend")
    assert_equal [["shop", 0], ["title", 0], ["status", 0]], bare("belongs_to :shop\nvalidates :title, on: :create\nenum :status, { open: 0 }")
    assert_equal [["close", 0], ["late?", 0]], bare("before_action :close, if: :late?, only: :index")
    # The host gets what its callers pass, the request nothing.
    assert_equal [["host", nil], ["request", 0]], bare("delegate :host, to: :request, prefix: true")
    assert_equal [["host", nil], ["request", nil]], bare("delegate :host, to: 'request'")
    # A scope hands on what its callers pass, and Active Admin hands a method
    # of `before_save` the record.
    assert_equal [["recent", nil]], bare("scope :recent, -> { order(:x) }").first(1)
    assert_equal [["close", nil]], bare("before_save :close")
    # The block of a library's macro may run on an object with the same words.
    assert_equal [["close", 0]], bare("included do\n  after_commit :close\nend")
    assert_equal [["close", nil]], bare("aasm do\n  event(1) { after_commit :close }\nend")
    assert_equal [["close", nil]], bare("def self.add = before_action(:close)")
    assert_empty bare("with_options(1) { before_action only: :close }")
    # Every other key may name a method that gets a value.
    assert_equal [["lines", 0], ["count", nil]], bare("has_many :lines, before_add: :count")
    assert_equal [["user", nil]], bare("Report.attribute :user")
    assert_equal [["state", 0], ["close", nil]], bare("attribute :state, default: :close")
    assert_equal [["user", nil]], bare("attribute :user", "b.rb" => "module Fields\n  def attribute(name) = send(name, 1)\nend\n")
  end

  # `render` of a class that is no controller answers no controller.
  def test_a_method_of_a_class_apart_leaves_the_claim
    page = "class Pages\n  def show = render(:edit)\nend"
    writer = { "b.rb" => "class Writer\n  def render(name) = send(name)\nend\n" }
    apart = { "::Pages" => [], "::Writer" => [] }

    assert_empty bare(page, writer, apart)
    assert_equal [["edit", nil]], bare(page, writer)
    assert_equal [["edit", nil]], bare(page, writer, { "::Pages" => ["::Writer"], "::Writer" => ["::Pages"] })
    assert_equal [["edit", nil]], bare(page, { "b.rb" => "module Writer\n  def render(name) = send(name)\nend\n" }, { "::Pages" => [] })
    assert_equal [["edit", nil]], bare(page, { "b.rb" => "Pages.define_method(:render) { |name| send(name) }\n" }, apart)
    # A block may run on a writer, and so may a def that a block holds.
    assert_equal [["edit", nil]], bare("class Pages\n  def show = writer.instance_eval { render(:edit) }\nend", writer, apart)
    assert_equal [["edit", nil]], bare("class Pages\n  Made = Class.new(Writer) do\n    def show = render(:edit)\n  end\nend", writer, apart)
    assert_equal [["edit", nil]], bare("class Pages\n  def self.show = render(:edit)\nend", writer, apart)
  end
end
