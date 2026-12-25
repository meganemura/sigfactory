# frozen_string_literal: true

# A find with a key of any class gives a record, or an array for an array. A
# def that then asks the value for what no array answers goes on with a record
# alone, and any other one may go on with the array.
SHOP = {
  "write" => {
    "app/models/desk.rb" => <<~RUBY,
      class Desk
        attr_accessor :loud, :kept

        def asks(key)
          found = Customer.find(key)
          found.name
          found
        end

        def after_a_test(key, sure)
          found = Customer.find_by(name: key)
          found ||= Customer.where(name: "Ada").find(key) if sure && @loud&.positive?
          if @loud && found
            found.name = keep(found.name)
          end
          found
        end

        def leaves(key)
          found = Customer.find(key)
          return nil unless found.name
          found
        end

        def on_one_way(key, sure)
          found = Customer.find(key)
          found.name if sure
          found
        end

        def on_the_right(key, sure)
          found = Customer.find(key)
          sure && found.name
          found
        end

        def of_an_array(key)
          found = Customer.find(key)
          found.present?
          found
        end

        def lent(key)
          found = nil
          later = -> { found }
          found = Customer.find(key)
          found.name
          later.call
        rescue NoMethodError
          later.call
        end

        def rescued(key)
          found = Customer.find(key)
          begin
            found.name
          rescue NoMethodError
            nil
          end
          found
        end

        def handed_out(key)
          found = Customer.find(key)
          @kept = found
          found.name
          found
        end

        def hushed(key)
          found = nil
          found ||= Customer.find(key) if @loud
          hush
          found.name if @loud
          found
        end

        # The desk is no controller, so another object may hold it and take the
        # value away.
        def after_another(key)
          found = nil
          found ||= Customer.find(key) if @loud
          found.name if @loud
          found
        end

        def of_a_written_key(key)
          found = Customer.find(kept = key)
          found.name
          kept
        end

        def in_an_argument(key)
          found = Customer.find(key)
          [found, keep(found.name)].first
        end

        def in_a_safe_call(key, other)
          found = Customer.find(key)
          other&.sub(found.name, "")
          found
        end

        def in_a_block(key)
          found = Customer.find(key)
          [].each { found.name }
          found
        end

        def held = @kept

        private

        def hush = @loud = nil
        def keep(one) = one
      end
    RUBY
    "app/models/wiper.rb" => <<~RUBY,
      class Wiper
        def wipe(desk) = desk.sure = nil
      end
    RUBY
    "app/controllers/desks_controller.rb" => <<~RUBY,
      class DesksController < ActionController::Base
        def show = head(:ok)

        private

        def take_first = @loud = Customer.first

        def a_find(key)
          found = Customer.find_by(name: key)
          found ||= Customer.where(name: "Ada").find(params[:id]) if @loud&.name?
          if @loud && found
            found.name = keep(found.name)
          end
          found
        end

        def keep(one) = one
      end
    RUBY
    "app/controllers/lent_controller.rb" => <<~RUBY
      class LentController < ActionController::Base
        attr_accessor :sure

        def show = head(:ok)

        private

        def set = @sure = Customer.first

        def by_another(key)
          found = nil
          found ||= Customer.find(key) if @sure
          Wiper.new.wipe(self)
          found.name if @sure
          found
        end

        def by_a_lambda(key)
          found = nil
          wipe = -> { @sure = nil }
          found ||= Customer.find(key) if @sure
          wipe.call
          found.name if @sure
          found
        end

        def by_a_target(key)
          found = nil
          found ||= Customer.find(key) if @sure
          self.sure, _other = nil, 1
          found.name if @sure
          found
        end

        def by_an_and(key)
          found = nil
          found ||= Customer.find(key) if @sure
          self.sure &&= nil
          found.name if @sure
          found
        end
      end
    RUBY
  },
  "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]]
}.freeze

# What a def gives where the key is an array, but where nothing is asked of it
# before the def goes on.
LIST = "[1]"
ADA = "Instance[%w[Customer ApplicationRecord ActiveRecord::Base Object]]"
CASES = [
  ["the def asks the record", nil, ADA, "Desk#asks"],
  ["the def asks it where a variable was tested before", nil, LIST, "Desk#after_a_test"],
  ["the def asks it before it returns", nil, ADA, "Desk#leaves"],
  ["one way does not ask", nil, LIST, "Desk#on_one_way"],
  ["the right part of an and asks", nil, LIST, "Desk#on_the_right"],
  ["an array answers it too", nil, LIST, "Desk#of_an_array"],
  ["a lambda holds the local", nil, LIST, "Desk#lent"],
  ["the def rescues", nil, LIST, "Desk#rescued"],
  ["a variable holds it before", nil, LIST, "Desk#held"],
  ["a call on self takes the test away", nil, LIST, "Desk#hushed"],
  ["an object that is no controller", nil, LIST, "Desk#after_another"],
  ["the key writes a local", nil, LIST, "Desk#of_a_written_key"],
  ["a controller asks it where a variable was tested before", nil, ADA, "DesksController#a_find"],
  ["another object takes the value away", nil, LIST, "LentController#by_another"],
  ["a kept lambda takes it away", nil, LIST, "LentController#by_a_lambda"],
  ["a writer among targets takes it away", nil, LIST, "LentController#by_a_target"],
  ["a writer with an and takes it away", nil, LIST, "LentController#by_an_and"],
  ["an array holds it before the call", nil, ADA, "Desk#in_an_argument"],
  ["a safe call may not run", nil, LIST, "Desk#in_a_safe_call"],
  ["a block may not run", nil, LIST, "Desk#in_a_block"]
].freeze
