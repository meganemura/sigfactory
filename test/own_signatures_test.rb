# frozen_string_literal: true

require "test_helper"

# What an app keeps of signatures that another tool or a person wrote. They
# may give a few methods of a library's class that no other signature
# declares, and hold methods in modules that no Ruby code defines. Neither
# makes a right call or a true signature a finding, and what is wrong in
# them is still one. Each test boots a copy of the shop, so it skips until
# the fixture's bundle is installed; SIGFACTORY_FIXTURE=required turns the
# skip into a failure.
class OwnSignaturesTest < Minitest::Test
  # One method of a class of the tracking library, and one of a class of
  # Rails. The shop has no RBS collection, so nothing else declares them.
  PARTIAL = <<~RBS
    module Tracking
      class Record < ActiveRecord::Base
      end
      class Shipment < Record
        def carrier: () -> String?
        class ActiveRecord_Relation < ActiveRecord::Relation
        end
      end
    end
    class ActionMailer::Base
      def signature: () -> String
    end
    class Probe
      def run: (String number) -> untyped
    end
  RBS

  PROBE = <<~RUBY
    class Probe
      def run(number)
        shipment = Tracking::Shipment.find_by!(number: number)
        shipment.delivered?
        shipment.carrier&.upcase
        shipment.scans.first&.place
        shipment.carier
        shipment.carrier&.upcse
        Tracking::Shipment.where(nmber: number)
        ActionMailer::Base.deliveries
        ActionMailer::Base.deliverys
      end
    end
  RUBY

  def test_a_librarys_class_keeps_the_methods_the_apps_signature_leaves_out
    assert_equal <<~TEXT, said(/\Aapp\/probe/, "sig/tracking.rbs" => PARTIAL, "app/probe.rb" => PROBE)
      app/probe.rb:7:13: [error] Type `::Tracking::Shipment` does not have method `carier`
      app/probe.rb:8:4: [error] Type `::String` does not have method `upcse`
      app/probe.rb:9:29: [error] Tracking::Shipment has no column nmber. Did you mean number? (columns: id, number, carrier)
      app/probe.rb:11:23: [error] Type `singleton(::ActionMailer::Base)` does not have method `deliverys`
    TEXT
  end

  # The form of a tool that writes a module for each group of methods: the
  # app defines neither Order::Aliases nor Order::Reading, and Active
  # Record's own Order::GeneratedRelationMethods holds a class method of
  # the model only once a relation was asked for it.
  MODULES = <<~RBS
    # resolve-type-names: false

    class ::Order < ::ApplicationRecord
      module ::Order::Reading
        def remark_was: () -> ::String?
      end
      module ::Order::Aliases
        include ::Order::Reading
        def remark?: () -> bool
        alias remark_asked? remark?
      end
      include ::Order::Aliases
      module ::Order::GeneratedRelationMethods
        def statuses: () -> untyped
        def stauses: () -> untyped
      end
      module ::Order::Discounts
        def discounted_total: () -> ::Integer
      end
      include ::Order::Discounts
    end
  RBS

  def test_a_module_of_the_signatures_alone_is_held_to_the_class_it_is_mixed_into
    assert_equal <<~TEXT, said(/\Asig\/modules/, "sig/modules.rbs" => MODULES.sub("    alias remark_asked? remark?\n", ""))
      sig/modules.rbs:14:4: [error] The signature declares Order::GeneratedRelationMethods#stauses, but the app's Order::GeneratedRelationMethods has no instance method stauses
      sig/modules.rbs:16:2: [error] The signature declares module Order::Discounts, but the app defines no class or module Order::Discounts, and Order has no instance method discounted_total
    TEXT
  end

  private

  # What check says of the files the pattern names, in a copy of the shop
  # with these files.
  def said(pattern, files)
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      files.each { |path, text| Probe.write(dir, path, text) }
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline")
      out.lines.grep(pattern).join.then { _1.empty? ? "#{out}#{err}" : _1 }
    end
  end
end
