# frozen_string_literal: true

require "test_helper"

# The blocks and lambdas that Rails runs on another object than the class
# body they are written in, checked in the booted shop: the block of a
# job's queue_as, of a model's generates_token_for, the lambda of
# rescue_from's `with:`, and the methods of an association's block. A name
# the object does not have is still refused in each.
class LibraryBlocksShopTest < Minitest::Test
  FILES = {
    "app/models/ticket.rb" => <<~RUBY,
      class Ticket < ApplicationRecord
        self.table_name = "orders"
        has_many :lines, -> { order(:id) }, class_name: "LineItem", foreign_key: :order_id do
          def newest = last
          def of(sku) = where(sku: sku)
          def oldest = frist
        end
        generates_token_for(:track, expires_in: 1.day) { note.to_s.last(4) }
        generates_token_for(:note) { ntoe }
      end
    RUBY
    "app/jobs/ticket_job.rb" => <<~RUBY
      class TicketJob < ActiveJob::Base
        queue_as { urgent? ? :fast : arguments.first.to_s }
        queue_as { urgnet? }
        queue_with_priority { urgent? ? 1 : 2 }
        rescue_from(ArgumentError, with: ->(error) { report(error) })
        rescue_from(KeyError, with: -> { reprot(nil) })

        def urgent? = true
        def report(error) = logger.info(error.to_s)
        def perform(name) = name
      end
    RUBY
  }.freeze

  def test_a_block_that_rails_runs_on_an_instance_is_checked_on_it
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      FILES.each do |path, text|
        FileUtils.mkdir_p(File.join(dir, File.dirname(path)))
        File.write(File.join(dir, path), text)
      end
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline", *FILES.keys)
      assert_equal ["app/jobs/ticket_job.rb:3:13: [error] Type `::TicketJob` does not have method `urgnet?`",
                    "app/jobs/ticket_job.rb:6:35: [error] Type `::TicketJob` does not have method `reprot`",
                    "app/models/ticket.rb:6:17: [error] Type `(::LineItem::ActiveRecord_Associations_CollectionProxy & ::Ticket::LinesAssociationExtension)` does not have method `frist`",
                    "app/models/ticket.rb:9:31: [error] Type `::Ticket` does not have method `ntoe`"],
                   out.lines(chomp: true).grep(/ticket/), out + err
    end
  end
end
