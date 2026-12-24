# frozen_string_literal: true
# Later code gives the model another finder by token.
# [name, nil, run-time value, target]
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "lib/bcrypt.rb" => <<~'RUBY',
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
    "app/models/clerk.rb" => <<~'RUBY',
      class Clerk < ApplicationRecord
        self.table_name = "customers"
        alias_attribute :password_digest, :email
        has_secure_password validations: false
        scope :named, -> { where.not(name: "") }
      end
    RUBY
    "app/models/front_door.rb" => <<~'RUBY',
      class FrontDoor
        def open(name, password) = Clerk.authenticate_by(name: name, password: password)
        def named(name, password) = Clerk.named.authenticate_by(name: name, password: password)
        def reset(token) = Clerk.find_by_password_reset_token(token)
        def named_reset(token) = Clerk.named.find_by_password_reset_token(token)
      end
    RUBY
    "app/models/loud_token.rb" => <<~'RUBY'
      class LoudToken
        def swap = Clerk.define_singleton_method(:find_by_token_for) { |*| 7 }
      end
    RUBY
  }
}.freeze
CASES = [
  ["by token", nil, "7", "FrontDoor#reset"],
  ["by token on a relation", nil, "7", "FrontDoor#named_reset"]
].freeze
