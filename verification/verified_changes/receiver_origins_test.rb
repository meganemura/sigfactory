# frozen_string_literal: true

require "minitest/autorun"
require_relative "receiver_origins"

class ReceiverOriginsTest < Minitest::Test
  def test_candidates_are_not_dispatch_evidence
    Dir.mktmpdir do |root|
      Dir.mkdir("#{root}/db")
      Dir.mkdir("#{root}/app")
      File.write("#{root}/db/schema.rb", <<~CODE)
        ActiveRecord::Schema[8.1].define do
          create_table "stories" do |t|
            t.string "title"
          end
        end
      CODE
      File.write("#{root}/app/example.rb", <<~CODE)
        module Label
          def title = "override"
        end
        class Base
          def inherited = true
        end
        class Story < Base
          include Label
          attr_reader :author
        end
      CODE
      inventory = VerifiedChanges::ReceiverOrigins.new
      inventory.declarations(root)
      inventory.index(root)
      assert_equal %i[column module], inventory.origins("Story", false, :title)
      assert_equal [:superclass], inventory.origins("Story", false, :inherited)
      assert_equal [:macro], inventory.origins("Story", false, :author)
      assert_empty inventory.origins("Story", true, :title)
    end
  end
end
