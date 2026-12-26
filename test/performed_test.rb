# frozen_string_literal: true

require "test_helper"
require "tmpdir"

# A parameter of a job's perform and of a
# mailer's action takes the union of what every call that names the class
# passes, as Active Job gives it back. The classes here are invented; the
# shop boots with them. Each name says why its parameter has a type, or has
# none.
class PerformedTest < Minitest::Test
  # Each job, with the code of its class ahead of perform.
  JOBS = {
    "Record" => "", "TextLater" => "", "TextNow" => "", "SetLater" => "", "List" => "", "LooseList" => "", "LooseHash" => "", "MadeOnly" => "", "Self" => "", "Mixed" => "", "Compared" => "",
    "Hash" => "", "Untyped" => "", "Handed" => "", "Sent" => "", "Scheduled" => "", "Named" => "", "Task" => "", "Called" => "",
    "Changed" => "before_perform { |job| job.arguments[0] = \"large\" }\n",
    "Rewritten" => "def deserialize(job_data)\n    super(job_data.merge(\"arguments\" => [\"large\"]))\n  end\n",
    "Watched" => "def deserialize(job_data)\n    super\n    @trace = job_data[\"trace\"]\n  end\n",
    "Found" => "around_perform do |job, block|\n    size_or_id = job.arguments[0]\n    size = size_or_id.is_a?(Integer) ? Crate.find(size_or_id) : size_or_id\n    job.arguments[0] = size\n    block.call\n  end\n",
    "FoundMaybe" => "around_perform(if: :id?) do |job, block|\n    size_or_id = job.arguments[0]\n    size = size_or_id.is_a?(Integer) ? Crate.find(size_or_id) : size_or_id\n    job.arguments[0] = size\n    block.call\n  end\n",
    "Again" => "retry_on(StandardError) { |job, error| raise error if job.arguments[0].nil? }\n"
  }.freeze
  # A type that says what the body needs, and no class.
  BY_ITS_BODY = /\A(?:untyped|top|::Sigfactory::_Needs_\w+)\z/
  CONCERN = <<~RUBY
    module CrateLabeled
      def label_later = MixedCrateJob.perform_later(self)

      # A module of the name that Rails gives its own runs on no mailer.
      module ClassMethods
        def sample = [new, :labeled]
      end
    end
  RUBY
  CRATE = <<~RUBY
    class Crate < ApplicationRecord
      self.table_name = "comments"
      include CrateLabeled
      extend CrateLabeled::ClassMethods

      def pack_later
        SelfCrateJob.perform_later(self)
        transaction { SelfCrateJob.set(wait: 1).perform_later(self) }
      end
    end
  RUBY
  MAILER = <<~RUBY
    class CrateMailer < ActionMailer::Base
      def packed(size) = mail(to: "shop@example.com", subject: size.inspect)

      def labeled(size) = mail(to: "shop@example.com", subject: size.inspect)

      def aimed(size) = mail(to: "shop@example.com", subject: size.inspect)
    end
  RUBY
  CALLER = <<~RUBY
    class CrateCaller
      def self.run(any)
        RecordCrateJob.perform_later(Crate.first!)
        TextLaterCrateJob.perform_later("large".html_safe)
        TextNowCrateJob.perform_now("large".html_safe)
        SetLaterCrateJob.perform_later(1)
        SetLaterCrateJob.set(wait: 1).perform_later("large")
        ListCrateJob.perform_later([1, 2])
        LooseListCrateJob.perform_later([any].map { |one| one })
        LooseHashCrateJob.perform_later({ 1 => any }.merge({ 2 => 3 }))
        MadeOnlyCrateJob.new(1).enqueue
        ComparedCrateJob.perform_later(1)
        ComparedCrateJob.name == any
        HashCrateJob.perform_later({ "size" => 1 })
        UntypedCrateJob.perform_later(any)
        HandedCrateJob.perform_later(1)
        run_later(HandedCrateJob)
        SentCrateJob.perform_later(1)
        SentCrateJob.public_send(:perform_later, "large")
        ScheduledCrateJob.perform_later(1)
        NamedCrateJob.perform_later(1)
        lookup("NamedCrateJob")
        TaskCrateJob.perform_later(1)
        CalledCrateJob.new.perform(1)
        ChangedCrateJob.perform_later(1)
        RewrittenCrateJob.perform_later(1)
        WatchedCrateJob.perform_later(1)
        AgainCrateJob.perform_later(1)
        FoundCrateJob.perform_later(1)
        FoundCrateJob.perform_later(Crate.first!)
        FoundMaybeCrateJob.perform_later(1)
        CrateMailer.packed(Crate.first!).deliver_later
        CrateMailer.with(size: 1).labeled(1).deliver_now
        CrateMailer.labeled("large").deliver_later
        CrateMailer.aimed(1).deliver_later
        CrateMailer.public_send(:aimed, "large").deliver_later
        any.packed(:small)
        notify(:labeled)
      end

      def self.run_later(job) = job.perform_later("large")

      def self.lookup(name) = name

      def self.notify(name) = name
    end
  RUBY
  TASK = "task(:pack_crates) { TaskCrateJob.perform_later(\"large\") }\n"
  SCHEDULE = "pack:\n  class: ScheduledCrateJob\n  args: [large]\n"

  def test_a_job_and_a_mail_take_what_the_calls_on_their_class_pass
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      JOBS.each do |name, code|
        Probe.write(dir, "app/jobs/#{name.gsub(/(?<=[a-z])(?=[A-Z])/, "_").downcase}_crate_job.rb", <<~RUBY)
          class #{name}CrateJob < ActiveJob::Base
            #{code}
            def perform(size) = size
          end
        RUBY
      end
      { "app/models/concerns/crate_labeled.rb" => CONCERN, "app/models/crate.rb" => CRATE, "app/mailers/crate_mailer.rb" => MAILER,
        "app/models/crate_caller.rb" => CALLER, "lib/tasks/crates.rake" => TASK,
        "config/recurring.yml" => SCHEDULE }.each { |path, text| Probe.write(dir, path, text) }
      File.write(File.join(dir, Sigfactory::Init::CONFIG), "\nSigfactory.infer_types = true\n", mode: "a")
      types = given(dir)
      assert_equal({ "Again.perform" => "::Integer",
                     "Called.perform" => "::Integer",
                     "Compared.perform" => "::Integer",
                     "Found.perform" => "::Crate",
                     "Hash.perform" => "::Hash[untyped, untyped]",
                     "List.perform" => "::Array[::Integer]",
                     "LooseHash.perform" => "::Hash[untyped, untyped]",
                     "LooseList.perform" => "::Array[untyped]",
                     "MadeOnly.perform" => "::Integer",
                     "Mixed.perform" => "::Crate",
                     "Record.perform" => "::Crate",
                     "Self.perform" => "::Crate",
                     "SetLater.perform" => "::Integer | ::String",
                     "Task.perform" => "::Integer | ::String",
                     "TextLater.perform" => "::String",
                     "TextNow.perform" => "::ActiveSupport::SafeBuffer",
                     "Watched.perform" => "::Integer",
                     "mailer.labeled" => "::Integer | ::String",
                     "mailer.packed" => "::Crate" },
                   types.reject { |_, type| type.match?(BY_ITS_BODY) }.sort.to_h)
      assert_equal JOBS.size + 3, types.size
      # Where the calls give no class, the body says what the parameter needs:
      # nothing in a perform that gives its size back, a method in an action.
      assert_equal %w[Changed.perform FoundMaybe.perform Handed.perform Named.perform Rewritten.perform Scheduled.perform Sent.perform Untyped.perform],
                   types.select { |_, type| type == "top" }.keys.sort
      assert_equal "::Sigfactory::_Needs_inspect", types["mailer.aimed"]

      # A class by a name that comes from outside may be any of them, so each
      # call on it counts for every job, and for every mailer.
      Probe.write(dir, "app/models/crate_lookup.rb", "class CrateLookup\n  def self.run(name) = name.constantize.perform_later(\"large\")\nend\n")
      assert_equal({ "SetLater.perform" => "::Integer | ::String",
                     "Task.perform" => "::Integer | ::String",
                     "TextLater.perform" => "::String",
                     "mailer.labeled" => "::Integer | ::String" },
                   given(dir).reject { |_, type| type.match?(BY_ITS_BODY) }.sort.to_h)
    end
  end

  # The type of the size of each job's perform and each mailer's action.
  def given(dir)
    status, _out, err = Shop.sigfactory(dir, "rbs")
    assert_equal 0, status, err
    Dir.glob(File.join(dir, "sig/sigfactory/*crate_{job,mailer}.rbs")).flat_map do |path|
      text = File.read(path)
      name = text[/class (?:::)?(\w+?)CrateJob/, 1] || "mailer"
      # The action comes first, the class method that delivers it after.
      text.lines.grep_v(/def self\./).join.scan(/def (perform|packed|labeled|aimed): \(\??(.*?) size[,)]/).map { |method, type| ["#{name}.#{method}", type] }.uniq(&:first)
    end.to_h
  end
end
