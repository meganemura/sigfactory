# Each job and each mailer here gets a String from a longer text that holds the
# call, from a method that its class gets while the app runs, or from a method
# of the mailer's own that changes what an action takes. The controls are named
# in a sentence, and keep their type.
# [name, nil, run-time value, target]
JOBS = %w[Told Listed Nightly Added Spoken].freeze
MAILERS = {
  "Tells" => "",
  "Joined" => "",
  "Runs" => "private def process_action(*all) = super(all.first, *all.drop(1).map(&:to_s))",
  "Sends" => "private def send_action(name, *all) = super(name, *all.map(&:to_s))",
  "Missing" => "def self.method_missing(name, *all) = super(name, *all.map(&:to_s))\n  def self.respond_to_missing?(*) = super",
  "Said" => ""
}.freeze
SHOP = {
  "write" => {
    **JOBS.to_h { |name| ["app/jobs/#{name.downcase}_job.rb", "class #{name}Job < ActiveJob::Base\n  def perform(size) = nil\nend\n"] },
    **MAILERS.to_h do |name, body|
      ["app/mailers/#{name.downcase}_mailer.rb", "class #{name}Mailer < ActionMailer::Base\n  #{body}\n  def packed(size) = mail(to: \"shop@example.com\", subject: size.inspect)\nend\n"]
    end,
    "app/mailers/concerns/widens.rb" => "module Widens\n  extend ActiveSupport::Concern\n  class_methods { def widen = packed(\"wide\").deliver_now }\nend\n",
    "config/schedule.rb" => "every 1.day do\n  runner \"ListedJob.perform_later('wide')\"\nend\n",
    "script/nightly.sh" => "#!/bin/sh\nbin/rails runner \"NightlyJob.perform_later('wide')\"\n",
    "config/initializers/added.rb" => "Rails.application.config.to_prepare { AddedJob.define_singleton_method(:widen) { perform_later(\"wide\") } }\n",
    "app/models/parcel_sender.rb" => <<~RUBY
      class ParcelSender
        def send_all
          #{JOBS.map { "#{_1}Job.perform_later(1)" }.join("\n    ")}
          #{MAILERS.keys.map { "#{_1}Mailer.packed(1).deliver_now" }.join("\n    ")}
        end

        def send_wide
          eval("ToldJob.perform_later('wide'); TellsMailer.packed('wide').deliver_now")
          AddedJob.widen
          JoinedMailer.extend(Widens::ClassMethods)
          JoinedMailer.widen
          Rails.logger.info("SpokenJob: a parcel is packed, and SaidMailer sends a letter")
        end
      end
    RUBY
  }
}.freeze
CASES = [
  *%w[Told Listed Nightly Added].map { ["JW #{_1}", nil, '"wide"', "#{_1}Job#perform(size)"] },
  ["JW a job named in a sentence keeps its type", nil, "1", "SpokenJob#perform(size)"],
  *%w[Tells Joined Runs Sends Missing].map { ["JW #{_1}", nil, '"wide"', "#{_1}Mailer#packed(size)"] },
  ["JW a mailer named in a sentence keeps its type", nil, "1", "SaidMailer#packed(size)"]
].freeze
