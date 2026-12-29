# frozen_string_literal: true

# Gives models of its own a password, on the bundle's own Active Record and
# a table in memory, and hands the contract the methods that they gained,
# what authenticate gave, and whether the records were valid. It loads no
# application, and a digest of its own stands for bcrypt, which the bundle
# may not hold.

require "tmpdir"
require_relative "../../../conformance"
require_relative "secure_passwords"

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
TEXTS = { "right" => "right", "wrong" => "wrong", "empty" => "", "long" => "é" * 37 }.freeze

Contracts::Conformance.run("secure_passwords", application: false, plan: :required) do |check|
  require "active_record"

  ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:")
  ActiveRecord::Schema.verbose = false
  ActiveRecord::Schema.define do
    create_table(:sigfactory_members) do |t|
      t.string :password_digest
      t.string :recovery_digest
    end
  end
  made = lambda do |&body|
    Class.new(ActiveRecord::Base) do
      def self.name = "SigfactoryMember"
      self.table_name = "sigfactory_members"
      class_exec(&body)
    end
  end

  dir = nil
  results = check.observing do
    # Only a bundle without bcrypt can show what its lack does.
    unless Gem.loaded_specs.key?("bcrypt")
      check.holds("without bcrypt, has_secure_password raises LoadError while the class loads") do
        kept, $stderr = $stderr, StringIO.new
        made.call { has_secure_password }
        false
      rescue LoadError => error
        error.path == "bcrypt"
      ensure
        $stderr = kept
      end
    end
    # Each has_secure_password asks for bcrypt, so the stand-in stays on the
    # load path until the last model is made.
    dir = Dir.mktmpdir
    File.write(File.join(dir, "bcrypt.rb"), BCRYPT)
    $LOAD_PATH.unshift(dir)
    member = made.call { has_secure_password }
    check.holds("authenticate reads the digest that was saved, and password is gone after a load") do
      saved = member.create!(password: "right")
      found = member.find(saved.id)
      found.password.nil? && found.valid? && found.authenticate("right").equal?(found) && found.authenticate("wrong") == false
    end
    check.holds("a password_challenge must be the password that was saved, and a text of spaces is a password") do
      saved = member.create!(password: "right")
      valid = { "right" => true, "wrong" => false }.all? { |text, held| member.find(saved.id).tap { _1.password_challenge = text }.valid? == held }
      saved.password = "   "
      valid && saved.authenticate("   ").equal?(saved) && saved.authenticate("right") == false
    end
    check.holds("the length is asked only of a password that is not blank") do
      member.new(password: " " * 73).valid? && !member.new(password: "a" * 73).valid?
    end
    check.holds("with validations: false a record with no password is valid") do
      made.call { has_secure_password validations: false }.new.valid?
    end
    check.holds("a column of the digest that is missing raises when a password is assigned") do
      made.call { has_secure_password :pin }.new(pin: "right")
      false
    rescue NoMethodError
      true
    end
    defines = %w[password recovery].to_h do |attribute|
      model = made.call { has_secure_password attribute.to_sym, validations: false }
      module_of = model.ancestors.grep(ActiveModel::SecurePassword::InstanceMethodsOnActivation).first
      [attribute, module_of.instance_methods(false).map(&:to_s).sort]
    end
    assigned = Contracts::SecurePasswords::ASSIGNED.transform_values do |given, confirmation|
      record = member.new
      given.each { |word| record.password = word && TEXTS.fetch(word) }
      record.password_confirmation = confirmation && TEXTS.fetch(confirmation)
      gave = %w[right wrong empty].map do |word|
        value = record.authenticate(TEXTS.fetch(word))
        value.equal?(record) ? "record" : value.inspect
      end
      [gave, record.valid?]
    end
    { "defines" => defines, "assigned" => assigned }
  ensure
    $LOAD_PATH.delete(dir)
    FileUtils.remove_entry(dir) if dir
  end
  check.saw(results:)
end
