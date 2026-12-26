# frozen_string_literal: true

# Asks a model with a password for its records on the bundle's own Active
# Record, on tables of its own in memory: with the right password, a wrong
# one, one of nobody, and a blank one, on the class, on a relation, on an
# association's relation, and on a collection, and by the token that
# resets the password. It hands the contract what each call gave. It loads
# no application, and a digest of its own stands for bcrypt, which the
# bundle may not hold: no type rests on how a password is compared.

require "tmpdir"
require_relative "../../../conformance"

BCRYPT = <<~RUBY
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

Contracts::Conformance.run("password_finders", application: false, plan: :required) do |check|
  require "active_record"

  ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:")
  ActiveRecord::Schema.verbose = false
  ActiveRecord::Schema.define do
    create_table(:sigfactory_desks)
    create_table(:sigfactory_clerks) do |t|
      t.string :email
      t.string :password_digest
      t.integer :desk_id
    end
  end
  ActiveRecord::Base.generated_token_verifier = ActiveSupport::MessageVerifier.new("sigfactory", digest: "SHA256", serializer: JSON)
  clerk = Class.new(ActiveRecord::Base) do
    def self.name = "SigfactoryClerk"
    self.table_name = "sigfactory_clerks"
  end
  Dir.mktmpdir do |dir|
    File.write(File.join(dir, "bcrypt.rb"), BCRYPT)
    $LOAD_PATH.unshift(dir)
    clerk.has_secure_password
  ensure
    $LOAD_PATH.delete(dir)
  end
  Object.const_set(:SigfactoryClerk, clerk)
  desk = Class.new(ActiveRecord::Base) do
    def self.name = "SigfactoryDesk"
    self.table_name = "sigfactory_desks"
    has_many :clerks, class_name: "SigfactoryClerk", foreign_key: :desk_id
  end

  root = Gem.loaded_specs.fetch("activerecord").full_gem_path
  check.holds("a model answers authenticate_by with the def of the locked file") { clerk.method(:authenticate_by).source_location&.first == File.join(root, "lib/active_record/secure_password.rb") }
  check.holds("no relation class answers authenticate_by itself before a call") { [clerk.all, desk.new.clerks].none? { _1.class.method_defined?(:authenticate_by) } }

  check.observing do
    home = desk.create!
    held = clerk.create!(email: "aki", password: "right", desk_id: home.id)
    saw = ->(value) { value.nil? ? "nil" : value == held && value.instance_of?(clerk) ? "record" : value.class.name }
    right = { email: "aki", password: "right" }
    token = held.password_reset_token
    check.saw(classes: {
      "right" => saw.(clerk.authenticate_by(right)), "wrong" => saw.(clerk.authenticate_by(email: "aki", password: "left")), "nobody" => saw.(clerk.authenticate_by(email: "ken", password: "right")),
      "blank" => saw.(clerk.authenticate_by(email: "aki", password: "")), "scoped" => saw.(clerk.where(email: "aki").authenticate_by(right)), "scoped_out" => saw.(clerk.where(email: "ken").authenticate_by(right)),
      "association" => saw.(home.clerks.where(email: "aki").authenticate_by(right)), "proxy" => saw.(home.clerks.authenticate_by(right)),
      "token" => saw.(clerk.find_by_password_reset_token(token)), "token_scoped" => saw.(clerk.where(email: "aki").find_by_password_reset_token(token)),
      "token_unknown" => saw.(clerk.find_by_password_reset_token("none"))
    })
  end
end
