# What Rails makes (password finders, later deliveries, merges of relations, questions of a text, a delegate to a view), beside one way at a time to replace it.
bcrypt = "require \"digest\"\nmodule BCrypt\n  class Engine\n    MIN_COST = 4\n    def self.cost = MIN_COST\n  end\n  class Password < String\n    def self.create(secret, cost: nil) = new(Digest::SHA256.hexdigest(secret))\n    def is_password?(secret) = to_s == Digest::SHA256.hexdigest(secret)\n    def salt = self[0, 29]\n  end\nend\n"
clerk = "class Clerk < ApplicationRecord\n  self.table_name = \"customers\"\n  alias_attribute :password_digest, :email\n  has_secure_password validations: false\n  scope :named, -> { where.not(name: \"\") }\nend\n"
shopper = "class Shopper < ApplicationRecord\n  self.table_name = \"customers\"\n  scope :named, -> { where.not(name: \"\") }\n  has_many :parcels, foreign_key: :customer_id do\n    def heavy = where(id: 1)\n  end\nend\n"
line = "class Zline\n  delegate :tag, :link_to, to: :@view\n  def initialize(view) = @view = view\n  def br = tag.br\n  def link = link_to(\"x\", \"/y\")\nend\n"
helper = "module ZlineHelper\n  def zline = Zline.new(self)\nend\n"
use = <<~R
  class Zuse
    def open = Clerk.authenticate_by(name: made.name, password: "p")
    def open_named = Clerk.named.authenticate_by(name: made.name, password: "p")
    def shut = Clerk.authenticate_by(name: "nobody", password: "p")
    def reset = Clerk.find_by_password_reset_token(made.password_reset_token)
    def reset_named = Clerk.named.find_by_password_reset_token(made.password_reset_token)
    def token = made.password_reset_token
    def later = ReceiptMailer.receipt(Order.first).deliver_later
    def strict = ReceiptMailer.receipt(Order.first).deliver_later!(wait: 60)
    def copied = ReceiptMailer.with(copy: true).receipt(Order.first).deliver_later
    def merged = Shopper.all.merge(Shopper.new.parcels.order(:id))
    def cut = Shopper.all.merge(Shopper.new.parcels.order(:id)).limit(1)
    def merged_named = Shopper.all.merge(Shopper.new.parcels.order(:id)).named
    def state = "draft".inquiry
    def asked = "draft".inquiry.paid?
    def bare = "draft".inquiry.empty?
    def linked = ZviewsController.helpers.zline.link
    def broken = ZviewsController.helpers.zline.br
    def tagged = ZviewsController.helpers.zline.tag
    private
    def made = Clerk.find_or_create_by!(name: "zed") { |one| one.password = "p" }
  end
R
base = { "app/controllers/zviews_controller.rb" => "class ZviewsController < ActionController::Base\n  helper ZlineHelper\nend\n", "lib/bcrypt.rb" => bcrypt, "app/models/clerk.rb" => clerk, "app/models/shopper.rb" => shopper, "app/models/parcel.rb" => "class Parcel < ApplicationRecord\n  self.table_name = \"orders\"\nend\n", "app/models/zline.rb" => line, "app/helpers/zline_helper.rb" => helper, "app/models/zuse.rb" => use }
init = ->(text) { { "config/initializers/zz.rb" => "Rails.application.config.to_prepare do\n#{text.gsub(/^/, "  ")}\nend\n" } }
in_clerk = ->(text) { { "app/models/clerk.rb" => clerk.sub(/end\n\z/, "#{text}\nend\n") } }
in_shopper = ->(from, to) { { "app/models/shopper.rb" => shopper.sub(from) { to } } }
mail = File.read("#{APP}/app/mailers/receipt_mailer.rb")
in_mail = ->(text) { { "app/mailers/receipt_mailer.rb" => mail.sub(/^class .*\n/) { "#{$&}  #{text}\n" } } }
ways = {
  "right" => {},
  "clerk joined name" => init.("Clerk.define_singleton_method(%w[authen ticate_by].join) { |**| 7 }"),
  "clerk extend made module" => init.("Clerk.extend(Module.new { def authenticate_by(**) = 7 })"),
  "clerk class_methods of a concern" => { "app/models/concerns/zfind.rb" => "module Zfind\n  extend ActiveSupport::Concern\n  class_methods do\n    def find_by_password_reset_token(*) = 7\n  end\nend\n" }.merge(in_clerk.("  include Zfind")),
  "clerk scope of the name" => in_clerk.("  define_singleton_method(:find_by) { |*, **| 7 }"),
  "clerk alias on the class" => in_clerk.("  class << self\n    alias_method :authenticate_by, :name_of\n    def name_of(**) = 7\n  rescue NameError\n    def authenticate_by(**) = 7\n  end"),
  "clerk find_by of Relation" => init.("ActiveRecord::Relation.class_eval { def find_by_token_for(*) = 7 }"),
  "clerk core find_by" => init.("ActiveRecord::Core::ClassMethods.prepend(Module.new { def find_by(*, **) = 7 })\nClerk.singleton_class.prepend(ActiveRecord::Core::ClassMethods)"),
  "clerk authenticate" => in_clerk.("  def authenticate_password(_) = 7\n  def authenticate(_) = 7"),
  "clerk new of a sti" => in_clerk.("  def self.instantiate(*, **) = Zother.new"  ).merge("app/models/zother.rb" => "class Zother\n  def password_digest = \"\"\n  def authenticate(*) = true\n  def authenticate_password(*) = true\n  def password_salt = \"\"\nend\n"),
  "clerk token kept elsewhere" => in_clerk.("  def generate_token_for(*) = 7"),
  "clerk reset token def" => in_clerk.("  define_method(:password_reset_token) { 7 }"),
  "clerk own reset option" => { "app/models/clerk.rb" => clerk.sub("validations: false", "validations: false, reset_token: false").sub(/end\n\z/, "  def password_reset_token = :a\n  def self.find_by_password_reset_token(*) = 7\nend\n") },
  "mail joined name" => init.("ActionMailer::MessageDelivery.define_method(%w[deliver later].join(\"_\")) { |*| 7 }"),
  "mail prepend" => init.("ActionMailer::MessageDelivery.prepend(Module.new { def deliver_later(*) = 7 })"),
  "mail enqueue" => init.("ActionMailer::MessageDelivery.class_eval { private def enqueue_delivery(*) = 7 }"),
  "mail job perform_later" => { "app/jobs/zjob.rb" => "class Zjob < ActionMailer::MailDeliveryJob\n  def self.perform_later(*) = 7\n  def self.set(*) = self\nend\n" }.merge(in_mail.("self.delivery_job = Zjob")),
  "mail job by config" => { "app/jobs/zjob.rb" => "class Zjob\n  def self.perform_later(*) = 7\n  def self.set(*) = self\nend\n", "config/initializers/zz.rb" => "Rails.application.config.action_mailer.delivery_job = \"Zjob\"\nRails.application.config.to_prepare { ActionMailer::Base.delivery_job = Zjob }\n" },
  "mail job by send" => { "app/jobs/zjob.rb" => "class Zjob\n  def self.perform_later(*) = 7\n  def self.set(*) = self\nend\n" }.merge(init.("ReceiptMailer.public_send(\"delivery_job=\", Zjob)")),
  "mail job by configure" => { "app/jobs/zjob.rb" => "class Zjob\n  def self.perform_later(*) = 7\n  def self.set(*) = self\nend\n" }.merge(in_mail.("def self.delivery_job = Zjob")),
  "mail job enqueue" => init.("ActionMailer::MailDeliveryJob.define_method(:enqueue) { |*| 7 }"),
  "mail job around" => init.("ActionMailer::MailDeliveryJob.around_enqueue { |_, block| block.call; 7 }"),
  "mail job aborts" => init.("ActionMailer::MailDeliveryJob.before_enqueue { throw :abort }"),
  "mail class method" => in_mail.("def self.receipt(*) = Struct.new(:deliver_later) { def deliver_later!(**) = 7 }.new(7)"),
  "mail with" => in_mail.("def self.with(*) = Class.new { def receipt(*) = self\n def deliver_later = 7 }.new"),
  "mail ConfiguredJob" => init.("ActiveJob::ConfiguredJob.class_eval { def perform_later(...) = 7 }"),
  "merge limit in the extension" => in_shopper.("def heavy = where(id: 1)", "def limit(*) = 7"),
  "merge named in the extension" => in_shopper.("def heavy = where(id: 1)", "def named = 7"),
  "merge extending" => in_shopper.("foreign_key: :customer_id do\n    def heavy = where(id: 1)\n  end", "-> { extending(Zlim) }, foreign_key: :customer_id").merge("app/models/zlim.rb" => "module Zlim\n  def limit(*) = 7\n  def named = 7\nend\n"),
  "merge extending made module" => in_shopper.("foreign_key: :customer_id do\n    def heavy = where(id: 1)\n  end", "-> { extending(Module.new { define_method(%w[lim it].join) { |*| 7 } }) }, foreign_key: :customer_id"),
  "merge extending block" => in_shopper.("foreign_key: :customer_id do\n    def heavy = where(id: 1)\n  end", "-> { extending { def limit(*) = 7 } }, foreign_key: :customer_id"),
  "merge extend option" => in_shopper.("foreign_key: :customer_id do\n    def heavy = where(id: 1)\n  end", "foreign_key: :customer_id, extend: Zlim").merge("app/models/zlim.rb" => "module Zlim\n  %w[limit named].each { |name| define_method(name) { |*| 7 } }\nend\n"),
  "merge extension includes" => in_shopper.("def heavy = where(id: 1)", "include Zlim").merge("app/models/zlim.rb" => "module Zlim\n  def limit(*) = 7\n  def named = 7\nend\n"),
  "merge extension later" => init.("Shopper::ParcelsAssociationExtension.define_method(:limit) { |*| 7 }") ,
  "merge extension extended" => in_shopper.("def heavy = where(id: 1)", "def self.extended(relation) = relation.define_singleton_method(:limit) { |*| 7 }"),
  "merge merge" => in_shopper.("def heavy = where(id: 1)", "def merge(*) = 7"),
  "merge spawn" => in_shopper.("def heavy = where(id: 1)", "def spawn = 7\n    def clone = 7"),
  "merge default scope" => { "app/models/parcel.rb" => "class Parcel < ApplicationRecord\n  self.table_name = \"orders\"\n  default_scope { extending(Zlim) }\nend\n", "app/models/zlim.rb" => "module Zlim\n  def limit(*) = 7\n  def named = 7\nend\n" },
  "text joined name" => init.("String.define_method(%w[in quiry].join) { 7 }"),
  "text question joined" => init.("Object.define_method(%w[paid ?].join) { 7 }"),
  "text question list" => init.("%i[paid? empty?].each { |name| ActiveSupport::StringInquirer.define_method(name) { 7 } }"),
  "text question Kernel" => init.("Kernel.module_eval \"def paid? = 7\""),
  "text question on String" => init.("String.alias_method :paid?, :size"),
  "text missing" => init.("ActiveSupport::StringInquirer.prepend(Module.new { def method_missing(*) = 7 })"),
  "text respond" => init.("ActiveSupport::StringInquirer.class_eval { private def respond_to_missing?(*) = false\n def method_missing(name, *) = 7 }"),
  "text comparable" => init.("Comparable.module_eval { def paid? = 7 }"),
  "text delegate" => init.("String.delegate :paid?, to: :size\nInteger.define_method(:paid?) { 7 }"),
  "text extend" => init.("Module.new { refine(String) { def inquiry = 7 } }"),
  "view helper def" => { "app/helpers/zline_helper.rb" => helper.sub("def zline", "def link_to(*) = 7\n  def tag(*) = 7\n  def zline") },
  "view helper joined" => { "app/helpers/zline_helper.rb" => helper.sub("def zline", "define_method(%w[link to].join(\"_\")) { |*| 7 }\n  def zline") },
  "view helper_method" => { "app/controllers/zcontroller.rb" => "class Zcontroller < ActionController::Base\n  helper ZlineHelper\n  helper_method :link_to\n  def link_to(*) = 7\nend\n", "app/models/zuse.rb" => use.gsub("ZviewsController.helpers", "Zcontroller.helpers") },
  "view another object" => { "app/models/zuse.rb" => use.gsub("ZviewsController.helpers.zline", "Zline.new(Zfake.new)"), "app/models/zfake.rb" => "class Zfake\n  def link_to(*) = 7\n  def tag = Struct.new(:br).new(7)\nend\n" },
  "view a struct" => { "app/models/zuse.rb" => use.gsub("ZviewsController.helpers.zline", "Zline.new(Struct.new(:tag) { def link_to(*) = 7 }.new(Struct.new(:br).new(7)))") },
  "view set later" => { "app/models/zuse.rb" => use.gsub("ZviewsController.helpers.zline", "ZviewsController.helpers.zline.tap { |one| one.instance_variable_set(:@view, Zfake.new) }"), "app/models/zfake.rb" => "class Zfake\n  def link_to(*) = 7\n  def tag = Struct.new(:br).new(7)\nend\n" },
  "view on the object" => { "app/models/zuse.rb" => use.gsub("ZviewsController.helpers.zline", "Zline.new(ZviewsController.helpers.dup.tap { |one| one.define_singleton_method(:link_to) { |*| 7 } })") },
  "view TagBuilder" => init.("ActionView::Helpers::TagHelper::TagBuilder.define_method(:br) { |*| 7 }"),
  "view Base" => init.("ActionView::Base.define_method(:link_to) { |*| 7 }"),
  "view UrlHelper" => init.("ActionView::Helpers::UrlHelper.module_eval { define_method(%w[link to].join(\"_\")) { |*| 7 } }")
}
ways.map { |name, more| [name, base.merge(more), "Zuse"] }
