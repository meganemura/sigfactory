# frozen_string_literal: true

require "test_helper"
require "tmpdir"

# The decisions kept in .sigfactory/results.json stand on the contracts of
# the run that made them. Another sigfactory may ship the same Ruby files
# with other contracts, and an app folder it ran in before keeps the file:
# a run with a changed contract decides again, and gives what a run with
# no kept decisions gives. A real shop runs the rounds here.
class ContractsKeyTest < Minitest::Test
  READER = <<~RUBY
    class RequestNotesController < ActionController::Base
      def index
        head :ok
      end

      private

      def noted = request
    end
  RUBY

  def test_a_changed_contract_decides_again
    Shop.require!(self)
    standing = Sigfactory::Contracts.shipped
    # The same contract, with a premise on a body no library holds, so its
    # type is withheld.
    broken = standing.map do |contract|
      next contract unless contract.name == "actionpack/request_and_response: ActionController::Metal#request"

      first, *rest = contract.premises
      contract.with(premises: [first.with(bodies: ["0" * 64]), *rest])
    end
    refute_equal standing, broken

    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, "config/sigfactory.rb"), "Sigfactory.types_from_bodies = true\n")
      FileUtils.mkdir_p(File.join(dir, "app/controllers"))
      File.write(File.join(dir, "app/controllers/request_notes_controller.rb"), READER)

      # Each contract set after the other, then again with nothing kept.
      typed = decided(dir, standing)
      withheld = decided(dir, broken)
      assert_equal "::ActionDispatch::Request", type_of(typed)
      assert_nil type_of(withheld)
      FileUtils.rm(File.join(dir, ".sigfactory/results.json"))
      assert_equal decided(dir, broken), withheld
      assert_equal typed, decided(dir, standing)
    end
  end

  def type_of(rows) = rows.find { _1["owner"] == "::RequestNotesController" && _1["name"] == "noted" }["type"]

  # The decided methods after a run with the contracts.
  def decided(dir, contracts)
    status, _out, err = Shop.sigfactory(dir, "rbs", contracts:)
    assert_equal 0, status, err
    JSON.parse(File.read(File.join(dir, ".sigfactory/results.json"))).fetch("methods")
  end
end
