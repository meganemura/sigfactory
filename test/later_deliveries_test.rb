# frozen_string_literal: true

require "test_helper"
require "tmpdir"
require "sigfactory/contracts"
require "sigfactory/workspace"

# The types of a mail that waits for a job. The small texts are read as
# Workspace reads an app's, and the signatures are written from the shop's
# facts.
class LaterDeliveriesTest < Minitest::Test
  C = Sigfactory::Contracts
  SHIPPED = C.shipped.select { _1.name.start_with?("actionmailer/later_deliveries") }
  EXPANSIONS = { "mail_delivery_jobs" => [{}] }.freeze
  OWNER = "ActionMailer::MessageDelivery"
  MEMBERS = C.expand(SHIPPED, EXPANSIONS).flat_map(&:typed)

  def facts(expansions = EXPANSIONS) = Shop.facts.with(expansions: Shop.facts.expansions.merge(expansions))

  def places(text)
    Dir.mktmpdir do |root|
      FileUtils.mkdir_p(File.join(root, "app/models"))
      File.write(File.join(root, "app/models/late.rb"), text)
      Sigfactory::Workspace.new(root, contracts: SHIPPED).send(:written_variables, ["app/models/late.rb"], facts)
    end
  end

  def signatures(expansions = EXPANSIONS) = Sigfactory::Signatures.of(facts(expansions), Shop.declarations, Shop.outlines, SHIPPED).values.join

  def reasons(expansions = EXPANSIONS)
    Sigfactory::Signatures.untyped(facts(expansions), Shop.declarations, Shop.outlines, SHIPPED).filter_map { |owner, entry| entry.reason if owner == OWNER && entry.subject.start_with?("method deliver_later") }
  end

  def test_a_mail_that_waits_gives_its_job_or_false
    assert_equal %w[deliver_later deliver_later!], MEMBERS.map(&:name).sort
    assert_includes signatures, "  def deliver_later: (?untyped options) -> (::ActiveJob::Base | false)\n"
    assert_includes signatures, "  def deliver_later!: (?untyped options) -> (::ActiveJob::Base | false)\n"
    assert_empty reasons
  end

  def test_a_mailer_with_another_kind_of_job_leaves_both_untyped
    without = { "mail_delivery_jobs" => [] }
    refute_match(/def deliver_later!?: .*ActiveJob/, signatures(without))
    assert_equal 2, reasons(without).grep(/delivery_job/).size
  end

  def test_what_takes_the_types_away
    keys = MEMBERS.flat_map { [_1.method_name, *_1.makes.map { |made| "#{C.factory(made)}#new" }] }.uniq
    assert_empty(["def send_it(mail) = mail.deliver_later", "class Order\n  def deliver = 7\nend"].select { |text| keys.any? { places(text).key?(_1) } })
    lost = ["class ActionMailer::MessageDelivery\n  def deliver_later(*) = 7\nend", "ActionMailer::MessageDelivery.prepend(Module.new { def deliver_later(*) = 7 })",
            "def swap(mail)\n  def mail.deliver_later(*) = 7\nend", "def swap(mail) = mail.define_singleton_method(:deliver_later) { 7 }"]
    assert_empty(lost.reject { places(_1).key?("#{OWNER}#deliver_later") })
  end
end
