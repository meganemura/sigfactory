# frozen_string_literal: true

require "test_helper"

# Two instance variables whose writes read each other, in a booted copy of
# the shop: a settings page edits a copy of the member who signed in, and
# puts it back once it is saved. The types come over several rounds, one of
# them late, and a write that is untyped by itself still takes both away.
class VariableCyclesShopTest < Minitest::Test
  SIGNS_IN = <<~RUBY
    module SignsIn
      extend ActiveSupport::Concern
      included { before_action :sign_in_member }

      def sign_in_member
        @member = Customer.find_by(id: session[:u].to_s)
        true
      end
    end
  RUBY
  MEMBERS = <<~RUBY
    class MembersController < ActionController::Base
      include SignsIn

      def index
        @copy = @member.dup
      end

      def update
        @copy = Customer.find(@member.id)
        @member = @copy if @copy.update(name: "x")
      end
    end
  RUBY

  def test_a_cycle_of_two_variables_has_the_type_of_what_comes_in
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, "config/sigfactory.rb"), "\nSigfactory.infer_types = true\n", mode: "a")
      Probe.write(dir, "app/controllers/concerns/signs_in.rb", SIGNS_IN)
      held = lambda do |members|
        Probe.write(dir, "app/controllers/members_controller.rb", members)
        status, _out, err = Shop.sigfactory(dir, "rbs")
        assert_equal 0, status, err
        [["signs_in", "@member"], ["members_controller", "@copy"]].map { |file, name| File.read(File.join(dir, "sig/sigfactory/#{file}.rbs"))[/^  #{name}: (.*)$/, 1] }
      end
      type = "::Customer | ::Customer & ::Customer::_Unsaved | nil"
      # In update the copy is the record that find gave, so no unsaved one
      # reaches the member.
      assert_equal ["::Customer | nil", type], held.(MEMBERS)
      assert_equal [nil, nil], held.(MEMBERS.sub("Customer.find(@member.id)", "JSON.parse(params[:copy])"))
    end
  end
end
