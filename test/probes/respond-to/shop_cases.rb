# frozen_string_literal: true

# What an action gives that ends with respond_to: the value of the arm that
# ran, nil for a format with no block. Each value is one the action gave in
# a booted app.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/controllers/plates_controller.rb" => <<~RUBY
      class PlatesController < ActionController::Base
        def control
          respond_to do |format|
            format.html { head :ok }
            format.json { "text" }
          end
        end
        def bare
          respond_to do |format|
            format.html
            format.json { 1.to_s }
          end
        end
        def picked
          respond_to do |format|
            format.html { [1, 2][params[:at]] }
            format.json { "text" }
          end
        end
        def empty
          respond_to do |format|
            format.html { () }
          end
        end
        def tested
          x = nil
          [1].each { x = 5 }
          respond_to do |format|
            format.html { x ? "a" : 1.succ }
          end
        end
        def early
          respond_to do |format|
            format.html { return 5 }
            format.json { "text" }
          end
        end
        def helped
          respond_to do |format|
            format.html { label(1) }
          end
        end
        def stopped
          respond_to do |format|
            format.html { raise "no" }
            format.json { "text" }
          end
        end
        def yielded
          respond_to { |format| format.html { @plate = [3, 4].first(params[:n]) } }
        end
        def twice
          respond_to do |format|
            format.html { "a" }
            respond_to { |inner| inner.html { 5.succ } }
          end
        end
        def spoken
          respond_to do |format|
            format.html { 5.then { _1 } }
          end
        end
        private def label(value) = value.to_s
      end
    RUBY
  }
}.freeze
CASES = [
  ["control", nil, '"text"', "PlatesController#control"],
  ["bare", nil, "nil", "PlatesController#bare"],
  ["an overload picked by an untyped argument", nil, "[1, 2]", "PlatesController#picked"],
  ["an empty arm", nil, "nil", "PlatesController#empty"],
  ["a test of an unfollowed local", nil, '"a"', "PlatesController#tested"],
  ["a return in an arm", nil, "5", "PlatesController#early"],
  ["a call on self", nil, '"1"', "PlatesController#helped"],
  ["a raise", nil, '"text"', "PlatesController#stopped"],
  ["a written ivar picked by an untyped argument", nil, "[3]", "PlatesController#yielded"],
  ["a nested respond_to", nil, '"a"', "PlatesController#twice"],
  ["then", nil, "5", "PlatesController#spoken"]
].freeze
