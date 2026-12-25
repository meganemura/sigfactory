# frozen_string_literal: true

require "test_helper"

# The line by which a record of Devise sends its own mails: which calls are
# that line, and which texts may put something else behind it.
class RecordMailsTest < Minitest::Test
  Mails = Sigfactory::RecordMails
  LINE = "devise_mailer.send(notification, self, *args)"
  SETUP = "Devise.setup do |config|\n  config.mailer = \"OrderMailer\"\nend\n"

  def body(line) = "module Shop\n  class Customer\n    def notify(notification, *args)\n      #{line}\n    end\n  end\nend\n"
  def owners(text) = Mails.sends(text).map(&:owner)

  def test_the_line_counts_in_a_method_of_the_record
    [LINE, "#{LINE}.deliver_later", "self.devise_mailer.public_send(notification, self)", "I18n.with_locale(:en) { #{LINE} }",
     "message = devise_mailer.__send__(notification, self, *args)"].each do |line|
      assert_equal ["Shop::Customer"], owners(body(line)), line
    end
  end

  def test_another_form_is_not_the_line
    ["devise_mailer.send(notification, *args)", "devise_mailer.send(self, notification)", "devise_mailer.send(*args)", "devise_mailer.send(notification, name, self)",
     "devise_mailer.send(notification, self) { 1 }", "devise_mailer.send(notification, self, &args)", "other.devise_mailer.send(notification, self)",
     "devise_mailer = args.first; devise_mailer.send(notification, self)", "devise_mailer(1).send(notification, self)", "tap { #{LINE} }",
     "args.first.instance_exec { #{LINE} }", "-> { #{LINE} }"].each do |line|
      assert_empty owners(body(line)), line
    end
  end

  def test_self_is_an_object_of_a_named_class
    ["def self.notify(notification) = devise_mailer.send(notification, self)", "class << self\n def notify(notification) = devise_mailer.send(notification, self)\nend",
     "define_method(:notify) { |notification| devise_mailer.send(notification, self) }", "devise_mailer.send(:x, self)"].each do |member|
      assert_empty owners("class Customer\n#{member}\nend\n"), member
    end
    assert_empty owners("def notify(notification) = devise_mailer.send(notification, self)\n")
  end

  def test_the_mailer_the_app_booted_with_is_no_other_one
    [SETUP, "Devise.mailer = \"OrderMailer\"\n", "::Devise.setup do |config|\n  config.secret = ENV[\"KEY\"]\n  config.mailer = \"OrderMailer\"\nend\n",
     body(LINE), "note = \"send mailers\"\n"].each do |text|
      assert_nil Mails.place({ "a.rb" => text }, "OrderMailer"), text
    end
  end

  def test_a_text_that_may_put_another_mailer_there_is_named
    ["Devise.setup do |config|\n  config.mailer = ENV[\"M\"] || \"OrderMailer\"\nend\n", "Devise.setup do |config|\n  config.mailer = \"OrderMailer\" if Rails.env.production?\nend\n",
     "Devise.setup do |config|\n  next if Rails.env.test?\n  config.mailer = \"OrderMailer\"\nend\n", "if ENV[\"M\"]\n  Devise.mailer = \"OrderMailer\"\nend\n",
     "Devise.mailer = \"OtherMailer\"\n", "Devise.mailer = OrderMailer\n", "Devise.mailer ||= \"OrderMailer\"\n", "Devise.mailer, x = \"OrderMailer\", 1\n",
     "Devise.setup do |config|\n  [config].each { |c| c.mailer = \"OrderMailer\" }\nend\n",
     "Devise.send(:mailer=, name)\n", "Devise.public_send(\"mailer=\", name)\n", "Devise.send(\"mail\" \"er=\", name)\n", "Devise.class_variable_set(:@@mailer_ref, x)\n",
     "Devise.send(\"mail\#{x}er=\", name)\n", "Devise.setup do |config|\n  LIST.each { |key, value| config.public_send(\"\#{key}=\", value) }\nend\n",
     "module Devise\n  @@mailer_ref = nil\nend\n"].each do |text|
      assert Mails.place({ "a.rb" => text }, "OrderMailer"), text
    end
  end

  def test_a_text_that_may_change_the_method_or_the_record_is_named
    ["class Customer\n  def devise_mailer = OtherMailer\nend\n", "alias_method :devise_mailer, :other\n", "allow(customer).to receive(:devise_mailer)\n",
     "customer.stub(\"devise_mailer\", OtherMailer) { 1 }\n", "Customer.select(\"id, name AS to_str\")\n", "Customer.select('name as \"to_path\"')\n", "Customer.select(\"name AS to_s\")\n"].each do |text|
      assert Mails.place({ "a.rb" => text }, "OrderMailer"), text
    end
  end

  # What the rest of sigfactory asks: the line defines on the mailer alone.
  def test_the_line_defines_a_method_on_the_mailer_alone
    text = body(LINE)
    texts = { "customer.rb" => text }
    offset = Mails.sends(text).first.offset
    wild = ->(given) { Sigfactory::Redefined.definitions(given).select { _1.names.nil? }.map(&:owners) }
    assert_equal [nil], wild.(texts)
    known = Sigfactory::GivenNames::NONE.with(mailed: { "customer.rb" => [text, { offset => Mails.owners("OrderMailer", plain: true) }] })
    Sigfactory::GivenNames.knowing(known) do
      assert_equal [["OrderMailer"]], wild.(texts)
      assert_equal Set[offset], Sigfactory::GivenNames.mails_in("customer.rb", text)
      # Another text at the path is not the one that was read.
      assert_empty Sigfactory::GivenNames.mails_in("customer.rb", "#{text}\n")
      assert_equal [nil], wild.({ "customer.rb" => "#{text}\n" })
    end
  end

  def test_a_record_with_a_text_of_its_own_may_name_a_helper
    assert_equal ["OrderMailer", "OrderMailer::HelperMethods"], Mails.owners("OrderMailer", plain: false)
  end

  def test_the_checker_s_call_runs_on_the_mailer
    text = body(LINE)
    known = { "customer.rb" => [text, { Mails.sends(text).first.offset => ["OrderMailer"] }] }
    call = Sigfactory::Parameters::Call.new(path: "customer.rb", line: 4, name: "send", kind: "untyped", receiver: "devise_mailer", receiver_type: nil, reached: [], arguments: [], keywords: {}, spread: nil, placed: nil, gives: nil)
    moved, other = Mails.received(known, [call, call.with(line: 9)])
    assert_equal ["typed", "singleton(::OrderMailer)", ["::Object#send"]], [moved.kind, moved.receiver_type, moved.reached]
    assert_equal call.with(line: 9), other
  end

  # What RSpec is set up with goes into groups of examples.
  # A method of a module runs there only where the mailer's class has the
  # module. Object's own runs on every class, and with no list any module may.
  def test_only_the_modules_of_the_mailer_answer_such_a_call
    on = ->(owner, beside, mixed: true) do
      method = Sigfactory::Parameters::Method.new(owner:, name: "tally", parameters: [], callers: [owner], open: nil, mixed:)
      Sigfactory::Parameters.on_a_class?("singleton(::LetterMailer)", method, beside)
    end
    assert on.("::Shop::Named", %w[Named])
    refute on.("::Shop::Named", %w[Signed])
    assert on.("::Shop::Named", nil)
    assert on.("::Object", [], mixed: false)
    assert on.("::Class", [], mixed: false)
    refute on.("::Order", nil, mixed: false)
  end

  def test_the_settings_of_rspec_mix_nothing_into_a_record
    text = "RSpec.configure do |config|\n  # config.include Other\n  config.include Helpers, type: :model\n  config.before { extend Late }\nend\nCustomer.include Late\n"
    kept = Mails.unconfigured(text)
    assert_equal [text.bytesize, text.lines.size], [kept.bytesize, kept.lines.size]
    assert_equal ["  nil", "  config.before { extend Late }", "Customer.include Late"], kept.lines.map(&:rstrip).values_at(2, 3, 5)
    ["RSpec.configure do |config|\n  config = Customer\n  config.include Late\nend\n", "RSpec.configure do |config|\n  [Customer].each { |config| config.include Late }\nend\n",
     "Other.configure { |config| config.include Late }\n"].each { |each| assert_equal each, Mails.unconfigured(each) }
  end

  def test_a_concern_is_active_supports_own
    ["module Broad\n  extend ActiveSupport::Concern\nend\n", "# A Concern of ours\n", "extend ::ActiveSupport::Concern\n"].each { |text| assert Mails.plain_concern?(text), text }
    ["include Desk::Concern\n", "module ActiveSupport\n  extend Concern\nend\n", "module Desk::Concern\nend\n"].each { |text| refute Mails.plain_concern?(text), text }
  end

  def test_a_module_joins_a_record_by_another_one
    mixed = [[nil, "Broad"], ["Broad", "Wide"], ["Shelf", "Sorted"], ["Kernel", "Loud"]]
    assert_equal Set["Broad", "Wide", "Loud"], Mails.joining(mixed, Set["Customer", "Kernel"])
    # A module without a name counts where it reaches a record, also through another.
    assert_equal [Set[], Set["*"], Set["Broad", "*"]], [[%w[Shelf *]], [%w[Customer *]], [%w[Customer Broad], %w[Broad *]]].map { Mails.joining(_1, Set["Customer"]) }
  end

  # The Ruby of a page: an option that has the name of a mixer mixes nothing.
  def test_a_page_that_may_mix_a_module_in
    ["LetterMailer.extend(Free)", "LetterMailer.send(:include, Free)", "LetterMailer.send(late, Free)", "LetterMailer.send(*late)", "way = :extend", "Wide.const_set(:Free, 1)"].each { |text| assert Mails.mixes?(text), text }
    ["f.text_field :name, prepend: \"$\", class: \"wide\"", "{ :include => 1 }", "row.send(late)", "render \"a\"", "\"we include it\""].each { |text| refute Mails.mixes?(text), text }
  end
end
