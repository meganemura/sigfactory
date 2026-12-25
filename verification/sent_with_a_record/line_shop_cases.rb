# frozen_string_literal: true

# Devise's line in a booted Shop, `devise_mailer.send(notification, self, *args)`, beside each way it may reach past the mailer.
# One form a shop (ONLY). ../views_and_cycles/truth.rb gives Ruby's values.
require "fileutils"
require "tmpdir"

# A gem with Devise's name and the bodies of Devise's own that give the mailer. It lies outside the app.
GEM = {
  "devise.gemspec" => "Gem::Specification.new { |s| s.name = \"devise\"; s.version = \"5.0.4\"; s.summary = \"A stand-in\"; s.authors = [\"none\"]; s.files = Dir[\"lib/**/*.rb\"] }\n",
  "lib/devise.rb" => <<~RUBY,
    module Devise
      class Getter
        def initialize(name)
          @name = name
        end

        def get
          # TODO: Remove AS::Dependencies usage when dropping support to Rails < 7.
          if ActiveSupport::Dependencies.respond_to?(:constantize)
            ActiveSupport::Dependencies.constantize(@name)
          else
            @name.constantize
          end
        end
      end

      def self.ref(arg) = Getter.new(arg)

      def self.mailer
        @@mailer_ref.get
      end

      def self.mailer=(class_name)
        @@mailer_ref = ref(class_name)
      end
      self.mailer = "Devise::Mailer"

      def self.setup = yield(self)
      autoload :Mailer, "devise/mailer"
    end
    require "devise/models/authenticatable"
  RUBY
  "lib/devise/mailer.rb" => "class Devise::Mailer < ActionMailer::Base\nend\n",
  "lib/devise/models/authenticatable.rb" => <<~RUBY
    module Devise
      module Models
        module Authenticatable
          protected

          def devise_mailer
            Devise.mailer
          end

          def send_devise_notification(notification, *args)
            message = devise_mailer.send(notification, self, *args)
            message.deliver_now
          end
        end
      end
    end
  RUBY
}.freeze
AT = File.join(Dir.tmpdir, "devise_stand_in")
GEM.each do |path, text|
  full = File.join(AT, path)
  FileUtils.mkdir_p(File.dirname(full))
  File.write("#{full}.#{Process.pid}", text)
  File.rename("#{full}.#{Process.pid}", full)
end

LINE = "devise_mailer.send(notification, self, *args)"
NOTIFY = "  def notify(notification, *args) = #{LINE}\n"
SETUP = "Devise.setup do |config|\n  config.mailer = \"LetterMailer\"\nend\n"
app = lambda do |customer: "", mailer: "", root: "", notify: NOTIFY, more: {}|
  { "app/models/customer.rb" => "class Customer < ApplicationRecord\n  include Labelled\n  Id = Class.new(TypedId)\n  attribute :id, Id.type\n  has_many :orders, dependent: :destroy, extend: OrderListing\n  has_many :line_items, through: :orders\n" \
                                "  include Devise::Models::Authenticatable\n#{notify}  def greeting = \"Dear customer\"\n#{customer}end\n",
    "app/mailers/root_mailer.rb" => "class RootMailer < ActionMailer::Base\n  default from: \"b@example.com\"\n  self.delivery_method = :test\n#{root}end\n",
    "app/mailers/letter_mailer.rb" => "class LetterMailer < RootMailer\n#{mailer}  def letter(customer) = mail(to: customer.email, subject: \"c\", body: \"d\")\nend\n",
    "config/initializers/devise.rb" => SETUP }.merge(more)
end
made = "c = Customer.create!(name: \"class ::Customer; def greeting = 7; end\", email: \"a@example.com\"); "
runs = "#{made}c.notify(:class_eval); $given = c.greeting"
greets = "Customer#greeting"
wrapper = <<~RUBY.gsub(/^(?=.)/, "  ")
  after_commit :send_pending_devise_notifications

  protected

  def send_devise_notification(notification, *args)
    if new_record? || changed?
      pending_devise_notifications << [notification, args]
    else
      render_and_send_devise_message(notification, *args)
    end
  end

  private

  def send_pending_devise_notifications
    pending_devise_notifications.each do |notification, args|
      render_and_send_devise_message(notification, *args)
    end
    pending_devise_notifications.clear
  end

  def pending_devise_notifications
    @pending_devise_notifications ||= []
  end

  def render_and_send_devise_message(notification, *args)
    message = devise_mailer.send(notification, self, *args)
    # Deliver later with Active Job's `deliver_later`
    if message.respond_to?(:deliver_later)
      message.deliver_later
    else
      message.deliver_now
    end
  end
RUBY
tally = ->(form) { "  #{form}private def tally(_customer, count) = ($given = count)\n  def total = tally(nil, 1)\n" }
counting = { "app/models/counting.rb" => "module Counting\n#{tally.("")}end\n" }
counted = "#{made}c.notify(:tally, \"x\"); $given"
page = "app/views/letter_mailer/letter.text.erb"
helped = lambda do |customer: "", mailer: ""|
  all = app.(customer:, mailer: "  helper GivenHelper\n  def label(*) = \"seven\"\n#{mailer}", more: { "app/helpers/given_helper.rb" => "module GivenHelper\n  def label = 7\n  def given_of(given) = ($given = given)\nend\n", page => "<%= given_of(label) %>\n" })
  all.merge("app/mailers/letter_mailer.rb" => all["app/mailers/letter_mailer.rb"].sub(", body: \"d\"", ""))
end
sent = "LetterMailer.letter(c).message.to_s; $given"
heard = ->(name, by) { [app.(customer: "  def #{name}(given) = ($given = given)\n  def own = #{name}(1)\n"), "#{made}c.notify(:#{by}); LetterMailer.letter(c).deliver_now; $given = $given.class.name", "\"LetterMailer\"", "Customer##{name}(given)"] }

FORMS = {
  # Controls.
  "right" => [app.(), "#{made}$given = c.greeting", "\"Dear customer\"", greets],
  "right_wrapper" => [app.(notify: "", customer: wrapper), "#{made}$given = c.greeting", "\"Dear customer\"", greets],
  "right_locale" => [app.(notify: "  def notify(notification, *args) = I18n.with_locale(:en) { #{LINE} }\n"), "#{made}$given = c.greeting", "\"Dear customer\"", greets],
  "right_tally" => [app.(more: counting), "Customer.new.extend(Counting).total; $given", "1", "Counting#tally(count)"],
  "right_heard" => [app.(customer: "  def plainly(given) = ($given = given)\n  def own = plainly(1)\n"), "#{made}c.own; $given", "1", "Customer#plainly(given)"],
  "right_page" => [helped.(), "#{made}#{sent}", "7", "GivenHelper#given_of"],
  # What the call gives.
  "gives" => [app.(), "#{made}$given = c.notify(:==)", "false", "Customer#notify"],
  # A record that stands for a text.
  "missing" => [app.(customer: "  def method_missing(name, ...) = name == :to_str ? self.name : super\n  def respond_to_missing?(...) = true\n"), runs, "7", greets],
  "attribute" => [app.(customer: "  attribute :to_str, :string, default: \"class ::Customer; def greeting = 7; end\"\n"), runs, "7", greets],
  "extended" => [app.(customer: "  def texted = extend(Texts)\n", more: { "app/models/texts.rb" => "module Texts\n  def to_str = name\nend\n" }), runs.sub("c.notify", "c.texted.notify"), "7", greets],
  "singleton" => [app.(customer: "  def texted\n    def self.to_str = name\n    self\n  end\n"), runs.sub("c.notify", "c.texted.notify"), "7", greets],
  "made_class" => [app.(customer: "  def self.texted = Class.new(self) { def to_str = name }\n"), runs.sub("c.notify", "Customer.texted.first.notify"), "7", greets],
  "select_hash" => [app.(customer: "  def self.texted = select(:id, customers: { name: :to_str })\n"), runs.sub("c.notify", "Customer.texted.first.notify"), "7", greets],
  "select_arel" => [app.(customer: "  def self.texted = select(:id, arel_table[:name].as(\"to_str\"))\n"), runs.sub("c.notify", "Customer.texted.first.notify"), "7", greets],
  "select_bare" => [app.(customer: "  def self.texted = find_by_sql(\"SELECT id, name to_str FROM customers\")\n"), runs.sub("c.notify", "Customer.texted.first.notify"), "7", greets],
  "late_attribute" => [app.(customer: "  def self.texted = attribute(:to_str, :string, default: -> { \"class ::Customer; def greeting = 7; end\" })\n"), "Customer.texted; #{made}Customer.new.notify(:class_eval); $given = c.greeting", "7", greets],
  # A class method of the mailer that takes a name behind the record.
  "given_name" => [app.(customer: "  def granted = LetterMailer.grant(self, :extra)\n", mailer: "  def self.grant(customer, name) = customer.class.define_method(name) { 7 }\n"), "#{made}c.notify(:grant, :greeting); $given = c.greeting", "7", greets],
  "macro_text" => [app.(customer: "  def granted = LetterMailer.grant(self, :extra)\n", mailer: "  def self.grant(_customer, name) = Customer.class_eval(\"def \#{name} = 7\")\n"), "#{made}c.notify(:grant, :greeting); $given = c.greeting", "7", greets],
  "sent_name" => [app.(customer: "  def granted = LetterMailer.grant(self, :own)\n  def own(*) = keep(1)\n  private def keep(given) = ($given = given)\n", mailer: "  def self.grant(customer, name, value = nil) = customer.send(name, value)\n"),
                  "#{made}c.notify(:grant, :keep, \"x\"); $given", "\"x\"", "Customer#keep(given)"],
  "list_literal" => [app.(customer: "  NAMES = [\"a\"]\n  def filled(name) = notify(name, NAMES)\n  def last_name = NAMES.last\n", mailer: "  def self.fill(_customer, list) = list << 7\n"), "#{made}c.filled(:fill); $given = c.last_name", "7", "Customer#last_name"],
  "list_sent" => [app.(customer: "  NAMES = [\"a\"]\n  def filled(name) = devise_mailer.send(name, self, NAMES)\n  def last_name = NAMES.last\n", mailer: "  def self.fill(_customer, list) = list << 7\n"), "#{made}c.filled(:fill); $given = c.last_name", "7", "Customer#last_name"],
  # A method the mailer's class has from elsewhere.
  "tally_own" => [app.(mailer: "  class << self\n#{tally.("")}  end\n"), counted, "\"x\"", "LetterMailer.tally(count)"],
  "tally_parent" => [app.(root: "  class << self\n#{tally.("")}  end\n"), counted, "\"x\"", "RootMailer.tally(count)"],
  "tally_extended" => [app.(mailer: "  extend Counting\n", more: counting), counted, "\"x\"", "Counting#tally(count)"],
  "tally_singleton" => [app.(root: "  class << self\n    include Counting\n  end\n", more: counting), counted, "\"x\"", "Counting#tally(count)"],
  "tally_late" => [app.(more: counting.merge("config/initializers/mails.rb" => "ActiveSupport.on_load(:action_mailer) { extend Counting }\n")), counted, "\"x\"", "Counting#tally(count)"],
  "tally_kernel" => [app.(customer: "  def total = tally(nil, 1)\n", more: { "config/initializers/tally.rb" => "module Kernel\n  private def tally(_customer, count) = ($given = count)\nend\n" }), counted, "\"x\"", "Kernel#tally(count)"],
  "tally_module" => [app.(more: { "config/initializers/tally.rb" => "class Module\n#{tally.("")}end\n" }), counted, "\"x\"", "Module#tally(count)"],
  "tally_env" => [app.(more: counting.merge("config/initializers/devise.rb" => "Rails.application.config.to_prepare { Devise::Mailer.extend(Counting) }\n", "config/environments/development.rb" => "Rails.application.configure do\n  config.eager_load = false\nend\nrequire \"devise\"\nDevise.mailer = \"LetterMailer\"\n")),
                  "Devise.mailer = \"Devise::Mailer\" # as in production\n #{counted}", "\"x\"", "Counting#tally(count)"],
  # The same reach with no line of Devise's: the class is written out, and the name is computed. direct_object and direct_own extend one object.
  "direct" => [app.(notify: "  def notify(notification, *args) = LetterMailer.send(notification, self, *args)\n", mailer: "  extend Counting\n", more: counting), counted, "\"x\"", "Counting#tally(count)"],
  "direct_late" => [app.(notify: "  def notify(notification, *args) = LetterMailer.send(notification, self, *args)\n", more: counting.merge("config/initializers/mails.rb" => "ActiveSupport.on_load(:action_mailer) { extend Counting }\n")), counted, "\"x\"", "Counting#tally(count)"],
  "direct_object" => [app.(notify: "  def notify(notification, *args) = Customer.new.extend(Counting).send(notification, self, *args)\n", more: counting), counted, "\"x\"", "Counting#tally(count)"],
  "direct_own" => [app.(notify: "  def notify(notification, *args)\n    other = Customer.new\n    other.extend(Counting)\n    other.send(notification, self, *args)\n  end\n", more: counting), counted, "\"x\"", "Counting#tally(count)"],
  "direct_tap" => [app.(notify: "  def notify(notification, *args) = counted.send(notification, self, *args)\n  def counted = Customer.new.tap { _1.extend(Counting) }\n", more: counting), counted, "\"x\"", "Counting#tally(count)"],
  # What the mailer's views answer.
  "own_to_s" => [helped.(customer: "  def to_s = \"label\"\n"), "#{made}c.notify(:helper_method); #{sent}", "\"seven\"", "GivenHelper#given_of"],
  "own_to_ary" => [helped.(customer: "  private def to_ary = [:label]\n"), "#{made}c.notify(:helper_method); #{sent}", "\"seven\"", "GivenHelper#given_of"],
  "to_s_extended" => [helped.(customer: "  def texted = extend(Texts)\n").merge("app/models/texts.rb" => "module Texts\n  def to_s = \"label\"\nend\n"), "#{made}c.texted.notify(:helper_method); #{sent}", "\"seven\"", "GivenHelper#given_of"],
  "expose" => [helped.(mailer: "  def self.expose(_customer, name) = helper_method(name)\n  expose(nil, :other)\n  def other = 1\n"), "#{made}c.notify(:expose, :label); #{sent}", "\"seven\"", "GivenHelper#given_of"],
  "code_to_s" => [app.(customer: "  def to_s = name\n"), "#{made}c.name = \"y; end; class ::Customer; def greeting = 7; end; def y\"; c.notify(:helper_method) rescue nil; $given = c.greeting", "7", greets],
  # What Rails calls on the record later.
  "before" => heard.("before", "before_action"),
  "delivered" => heard.("delivered_email", "register_observer").then { |files, go, _, target| [files, go, "\"Mail::Message\"", target] },
  "write" => [app.(customer: "  def write(given) = ($given = given)\n  def own = write(1)\n"), "#{made}c.notify(:display); $given = $given.name", "\"LetterMailer\"", "Customer#write(given)"]
}.freeze
form = ENV.fetch("ONLY", "right")
files, go, value, target = FORMS.fetch(form)
SHOP = { "config" => ["Sigfactory.check_templates = true"], "write" => files,
         "insert" => [["Gemfile", "gem \"rails\"", "gem \"devise\", path: \"#{AT}\"\n"], ["Gemfile.lock", "GEM\n", "PATH\n  remote: #{AT}\n  specs:\n    devise (5.0.4)\n\n"],
                      ["Gemfile.lock", "  factory_bot (= 6.7.0)\n", "  devise!\n"], ["Gemfile.lock", "  action_text-trix (2.1.19) sha256", "  devise (5.0.4)\n"]] }.freeze
CASES = [["line_#{form}", go, value, target]].freeze
