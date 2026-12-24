# frozen_string_literal: true

# The forms this check asked of five rules: each a small change of the
# fixture shop, the method whose type is asked for, and what to run in a
# booted shop to see its value. A form named *0* is a control: nothing
# there may change the value. write_cases.rb makes shops of them.

LEGACY = {
  "lib/legacy_adapter.rb" => <<~RUBY,
    class LegacyAdapter < ActiveRecord::ConnectionAdapters::AbstractAdapter
      def clean! = nil
    end
  RUBY
  "config/initializers/legacy.rb" => <<~RUBY
    ActiveRecord::ConnectionAdapters.register("legacy", "LegacyAdapter", Rails.root.join("lib/legacy_adapter.rb").to_s)
  RUBY
}.freeze

def connection(swap, more = {}, files: LEGACY, body: "", run: "HeldProbe.swap; HeldProbe.held")
  { write: files.merge("app/models/held_probe.rb" => <<~RUBY).merge(more), run:, target: "HeldProbe.held" }
    class HeldProbe < ApplicationRecord
      self.table_name = "orders"
      #{body}
      def self.swap
        #{swap}
      end

      def self.held = connection
    end
  RUBY
end

CONFIG = 'ActiveRecord::DatabaseConfigurations::HashConfig.new(Rails.env, "legacy", { adapter: "legacy", database: "x" })'
PACKS = { "config/initializers/packs.rb" => 'Rails.autoloaders.main.push_dir(Rails.root.join("packs/billing").to_s)' + "\n" }.freeze

def merged(swap: "", ext: "do\n    def heavy = where(id: 1)\n  end", more: {}, shopper: "", cut: "Shopper.all.merge(Shopper.new.parcels.order(:id)).limit(1)", run: "Swap.new.go; Desk.new.cut")
  { write: {
    "app/models/parcel_limit.rb" => "module ParcelLimit\n  def limit(*) = 7\nend\n",
    "app/models/parcel.rb" => "class Parcel < ApplicationRecord\n  self.table_name = \"orders\"\nend\n",
    "app/models/shopper.rb" => "class Shopper < ApplicationRecord\n  self.table_name = \"customers\"\n  #{shopper}\n  has_many :parcels, foreign_key: :customer_id #{ext}\nend\n",
    "app/models/desk.rb" => "class Desk\n  def cut = #{cut}\nend\n",
    "app/services/swap.rb" => "class Swap\n  def go\n    #{swap}\n  end\nend\n"
  }.merge(more), run:, target: "Desk#cut" }
end

NAMES = "module ParcelNames\n  def heavy = where(id: 1)\nend\n"
LOUD_QUEUE = "class LoudQueue\n  def self.set(*) = self\n  def self.perform_later(...) = 7\nend\n"

def mail(swap: "nil", more: {}, run: "Swap.new.go; ReceiptSender.new.later(5)")
  { write: {
    "app/models/receipt_sender.rb" => "class ReceiptSender\n  def later(order) = ReceiptMailer.receipt(order).deliver_later\nend\n",
    "app/services/swap.rb" => "class Swap\n  def go\n    #{swap}\n  end\nend\n"
  }.merge(more), run:, target: "ReceiptSender#later" }
end

BCRYPT = <<~'RUBY'
  require "digest"

  module BCrypt
    class Engine
      MIN_COST = 4
      def self.cost = MIN_COST
    end

    class Password < String
      def self.create(secret, cost: nil) = new(Digest::SHA256.hexdigest(secret))
      def is_password?(secret) = to_s == Digest::SHA256.hexdigest(secret)
      def salt = self[0, 29]
    end
  end
RUBY
LOUD_NAMES = "module LoudNames\n  def authenticate_by(...) = 7\nend\n"

def password(open: 'Clerk.authenticate_by(name: "a", password: "b")', clerk: "", swap: "nil", more: {}, run: "Swap.new.go; FrontDoor.new.open", target: "FrontDoor#open")
  { write: {
    "lib/bcrypt.rb" => BCRYPT,
    "app/models/clerk.rb" => "class Clerk < ApplicationRecord\n  self.table_name = \"customers\"\n  alias_attribute :password_digest, :email\n  has_secure_password validations: false\n  #{clerk}\nend\n",
    "app/models/front_door.rb" => "class FrontDoor\n  def open = #{open}\nend\n",
    "app/services/swap.rb" => "class Swap\n  def go\n    #{swap}\n  end\nend\n"
  }.merge(more), run:, target: }
end

def text(asked: '"draft".inquiry.paid?', swap: "nil", more: {}, run: "Swap.new.go; NoteState.new.asked", head: "")
  { write: {
    "app/models/note_state.rb" => "#{head}class NoteState\n  def state = \"draft\".inquiry\n  def asked\n    #{asked}\n  end\nend\n",
    "app/services/swap.rb" => "class Swap\n  def go\n    #{swap}\n  end\nend\n"
  }.merge(more), run:, target: "NoteState#asked" }
end
PAID = { "app/models/paid_note.rb" => "module PaidNote\n  def paid? = 7\nend\n" }.freeze

FORMS = {
  # connection
  "c0" => connection("nil"),
  "c0_packs" => connection("Mover.go", { **PACKS, "packs/billing/mover.rb" => "class Mover\n  def self.go = nil\nend\n" }),
  "c_configs_push" => connection("ActiveRecord::Base.configurations.configurations << #{CONFIG}\n    establish_connection(:legacy)"),
  "c_string" => connection(%q{instance_eval('establish_connection({ adapter: "legacy", database: "x" })')}),
  "c_packs" => connection("Mover.go", { **PACKS, "packs/billing/mover.rb" => "class Mover\n  def self.go = HeldProbe.establish_connection(adapter: \"legacy\", database: \"x\")\nend\n" }),
  "c_script" => connection('load Rails.root.join("script/move.rb").to_s', { "script/move.rb" => "HeldProbe.establish_connection(adapter: \"legacy\", database: \"x\")\n" }),
  "c_adapter_ivar" => connection("require Rails.root.join(\"lib/legacy_adapter.rb\").to_s\n    connection_pool.db_config.instance_variable_set(:@adapter_class, LegacyAdapter)"),
  "c_attr" => connection("self.connection = 7", body: "class << self\n    attr_accessor :connection\n  end"),
  "c_below" => connection("nil", { "app/models/held_below.rb" => "class HeldBelow < HeldProbe\n  def self.connection = 7\nend\n" }, run: "HeldBelow.held"),
  "c_temporary" => connection("nil", { "app/services/peek.rb" => "class Peek\n  def go = ActiveRecord::Tasks::DatabaseTasks.send(:with_temporary_pool, #{CONFIG}) { HeldProbe.held }\nend\n" }, run: "Peek.new.go"),
  # The value of these three is seen with RAILS_ENV=production, and of the
  # c_env ones with DATABASE_URL=legacy://localhost/x too.
  "c_env_url" => connection("nil", { "config/database.yml" => "development:\n  adapter: sqlite3\n  database: db/development.sqlite3\nproduction:\n  adapter: sqlite3\n  database: db/production.sqlite3\n  url: <%= ENV[\"DATABASE_URL\"] %>\n" }),
  "c_env_only" => connection("nil", { "config/database.yml" => "development:\n  adapter: sqlite3\n  database: db/development.sqlite3\nproduction:\n  adapter: sqlite3\n  database: db/production.sqlite3\n" }),
  # merge
  "m0" => merged(swap: "nil"),
  "m0_named" => merged(swap: "nil", ext: ", extend: ParcelNames", more: { "app/models/parcel_names.rb" => NAMES }),
  "m_include_late" => merged(swap: "Shopper::ParcelsAssociationExtension.include(ParcelLimit)"),
  "m_named_include_late" => merged(swap: "ParcelNames.include(ParcelLimit)", ext: ", extend: ParcelNames", more: { "app/models/parcel_names.rb" => NAMES }),
  "m_reopen" => merged(swap: 'load Rails.root.join("lib/more_names.rb").to_s', ext: ", extend: ParcelNames", more: { "app/models/parcel_names.rb" => NAMES, "lib/more_names.rb" => "module ParcelNames\n  def limit(*) = 7\nend\n" }),
  "m_string" => merged(swap: 'ParcelNames.module_eval("def limit(*) = 7")', ext: ", extend: ParcelNames", more: { "app/models/parcel_names.rb" => NAMES }),
  "m_hook_late" => merged(swap: "ParcelNames.define_singleton_method(:extended) { |one| one.extend(ParcelLimit) }", ext: ", extend: ParcelNames", more: { "app/models/parcel_names.rb" => NAMES }),
  "m_copy_late" => merged(swap: "ParcelNames.alias_method(:limit, :heavy)", ext: ", extend: ParcelNames", more: { "app/models/parcel_names.rb" => "module ParcelNames\n  def heavy(*) = 7\nend\n" }),
  "m_below" => merged(swap: "nil", shopper: "has_many :small_parcels, foreign_key: :customer_id, extend: ParcelLimit", cut: "Shopper.all.merge(Shopper.new.small_parcels.order(:id)).limit(1)",
                      more: { "app/models/small_parcel.rb" => "class SmallParcel < Parcel\nend\n" }),
  "m_mutates" => merged(swap: "nil", ext: ", extend: ParcelNames", more: { "app/models/parcel_names.rb" => "module ParcelNames\n  def heavy = extending!(ParcelLimit)\nend\n",
                                                                          "app/models/desk.rb" => "class Desk\n  def cut\n    all = Shopper.new.parcels.order(:id)\n    all.heavy\n    Shopper.all.merge(all).limit(1)\n  end\nend\n" }),
  "m_plain_mutates" => merged(swap: "nil", ext: "", more: { "app/models/desk.rb" => "class Desk\n  def cut\n    all = Shopper.new.parcels.order(:id)\n    all.extending!(ParcelLimit)\n    Shopper.all.merge(all).limit(1)\n  end\nend\n" }),
  "m_singleton" => merged(swap: "nil", ext: ", extend: ParcelNames", more: { "app/models/parcel_names.rb" => "module ParcelNames\n  def heavy = define_singleton_method(:limit) { |*| 7 }\nend\n",
                                                                            "app/models/desk.rb" => "class Desk\n  def cut\n    all = Shopper.new.parcels.order(:id)\n    all.heavy\n    all.limit(1)\n  end\nend\n" }),
  # later deliveries
  "d0" => mail,
  "d0_queue" => mail(more: { "app/models/loud_queue.rb" => LOUD_QUEUE }),
  "d_receiver_name" => mail(swap: "action_mailer = ActionMailer::Base\n    action_mailer.delivery_job = LoudQueue", more: { "app/models/loud_queue.rb" => LOUD_QUEUE }),
  "d_production" => mail(more: { "app/models/loud_queue.rb" => LOUD_QUEUE, "config/database.yml" => "development:\n  adapter: sqlite3\n  database: db/development.sqlite3\nproduction:\n  adapter: sqlite3\n  database: db/development.sqlite3\n", "config/environments/production.rb" => "Rails.application.configure do\n  config.secret_key_base = \"x\"\n  config.action_mailer.delivery_job = \"LoudQueue\"\nend\n" }),
  "d_packs" => mail(swap: "Mover.go", more: { **PACKS, "app/models/loud_queue.rb" => LOUD_QUEUE, "packs/billing/mover.rb" => "class Mover\n  def self.go = ReceiptMailer.delivery_job = LoudQueue\nend\n" }),
  "d_string" => mail(swap: 'ActionMailer::MessageDelivery.class_eval("def enqueue_delivery(*) = 7")'),
  "d_job_late" => mail(swap: "ActionMailer::MailDeliveryJob.prepend(LoudJob)", more: { "app/models/loud_job.rb" => "module LoudJob\n  def enqueue(*) = 7\nend\n" }),
  # passwords
  "p0" => password,
  "p_assoc_ext" => password(open: 'Shopper.new.clerks.authenticate_by(name: "a", password: "b")',
                           more: { "app/models/shopper.rb" => "class Shopper < ApplicationRecord\n  self.table_name = \"orders\"\n  has_many :clerks, foreign_key: :id, primary_key: :customer_id do\n    def authenticate_by(...) = 7\n  end\nend\n" }),
  "p0_assoc" => password(open: 'Shopper.new.clerks.authenticate_by(name: "a", password: "b")',
                        more: { "app/models/shopper.rb" => "class Shopper < ApplicationRecord\n  self.table_name = \"orders\"\n  has_many :clerks, foreign_key: :id, primary_key: :customer_id\nend\n" }),
  "p_scope_block" => password(open: 'Clerk.named.authenticate_by(name: "a", password: "b")', clerk: "scope(:named, -> { where.not(name: \"\") }) do\n    def authenticate_by(...) = 7\n  end"),
  "p_own_finder" => password(open: 'Clerk.find_by_password_reset_token("a")', clerk: "def self.find_by_password_reset_token(_token) = 7"),
  "p0_finder" => password(open: 'Clerk.find_by_password_reset_token("a")'),
  "p_other_finder" => password(open: 'Clerk.find_by_magic_reset_token("a")', clerk: "def self.find_by_magic_reset_token(_token) = 7"),
  "p_late_extend" => password(swap: "Clerk.extend(LoudNames)\n    Clerk.singleton_class.prepend(LoudNames)", more: { "app/models/loud_names.rb" => LOUD_NAMES }),
  "p_late_base" => password(swap: "ApplicationRecord.extend(LoudNames)", more: { "app/models/loud_names.rb" => LOUD_NAMES }),
  "p_late_relation" => password(open: 'Clerk.where(id: 1).authenticate_by(name: "a", password: "b")', swap: "Clerk.all.class.include(LoudNames)", more: { "app/models/loud_names.rb" => LOUD_NAMES }),
  "p_below" => password(clerk: 'def self.enter = authenticate_by(name: "a", password: "b")', more: { "app/models/boss.rb" => "class Boss < Clerk\n  def self.authenticate_by(...) = 7\nend\n" }, run: "Boss.enter", target: "Clerk.enter"),
  "p0_enter" => password(clerk: 'def self.enter = authenticate_by(name: "a", password: "b")', run: "Clerk.enter", target: "Clerk.enter"),
  "p_token_late" => password(open: 'Clerk.find_by_password_reset_token("a")', swap: "Clerk.token_definitions = { password_reset: Loud.new }",
                            more: { "app/models/loud.rb" => "class Loud\n  def resolve_token(_token) = 7\nend\n" }),
  # texts
  "t0" => text,
  "t0_other" => text(more: { "app/models/loud_note.rb" => "class LoudNote\n  def paid? = 7\nend\n" }),
  "t_below" => text(asked: "x = [LoudNote.new(\"a\"), 1].first\n    x.is_a?(ActiveSupport::StringInquirer) ? x.paid? : false", more: { "app/models/loud_note.rb" => "class LoudNote < ActiveSupport::StringInquirer\n  def paid? = 7\nend\n" }),
  "t_below_lost" => text(asked: "x = JSON.parse(\"null\") || LoudNote.new(\"a\")\n    x.is_a?(ActiveSupport::StringInquirer) ? x.paid? : false", more: { "app/models/loud_note.rb" => "class LoudNote < ActiveSupport::StringInquirer\n  def paid? = 7\nend\n" }),
  "t0_below_lost" => text(asked: "x = JSON.parse(\"null\") || LoudNote.new(\"a\")\n    x.is_a?(ActiveSupport::StringInquirer) ? x.paid? : false", more: { "app/models/loud_note.rb" => "class LoudNote < ActiveSupport::StringInquirer\nend\n" }),
  "t0_below" => text(asked: "x = [LoudNote.new(\"a\"), 1].first\n    x.is_a?(ActiveSupport::StringInquirer) ? x.paid? : \"draft\".inquiry.paid?", more: { "app/models/loud_note.rb" => "class LoudNote < ActiveSupport::StringInquirer\nend\n" }),
  "t_extend_one" => text(asked: "x = \"draft\".inquiry\n    x.extend(PaidNote)\n    x.paid?", more: PAID),
  "t_open_one" => text(asked: "x = \"draft\".inquiry\n    class << x\n      def paid? = 7\n    end\n    x.paid?"),
  "t_equal_one" => text(asked: "x = \"draft\".inquiry\n    x.define_singleton_method(:==) { |_| 7 }\n    x.paid?"),
  "t_string_late" => text(swap: 'load Rails.root.join("lib/more_text.rb").to_s', more: { "lib/more_text.rb" => "class String\n  def paid? = 7\nend\n" }),
  "t_comparable" => text(swap: "Comparable.define_method(:paid?) { 7 }"),
  "t_kernel" => text(swap: "Kernel.module_eval { define_method(:paid?) { 7 } }"),
  "t_include_late" => text(swap: "ActiveSupport::StringInquirer.include(PaidNote)", more: PAID),
  "t_object_include" => text(swap: "Object.include(PaidNote)", more: PAID),
  "t_refined" => text(head: "module PaidRefined\n  refine(String) { def paid? = 7 }\nend\nusing PaidRefined\n"),
  "t_env" => text(asked: "Rails.env.paid?", swap: "ActiveSupport::EnvironmentInquirer.define_method(:paid?) { 7 }"),
  "t0_env" => text(asked: "Rails.env.paid?")
}.freeze
