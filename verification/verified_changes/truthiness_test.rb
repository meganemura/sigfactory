# frozen_string_literal: true

require "minitest/autorun"
require_relative "truthiness"

class TruthinessTest < Minitest::Test
  def test_paths_and_finders
    Dir.mktmpdir do |root|
      FileUtils.mkdir_p("#{root}/app/models")
      File.write("#{root}/app/models/sample.rb", <<~CODE)
        class Person < ActiveRecord::Base
          def self.lookup
            if person = find_by(id: 1)
              person.name
            end
          end
        end
        class Custom < ActiveRecord::Base
          def self.find_by(*) = false
        end
        class Sample
          def early
            p = Person.find_by(id: 1)
            return unless p
            other = 2
            p.name
            p = nil
            p.name
          end
          def compound
            if (p = Person.find_by(id: 1)) && p.active?
              p.name
            end
          end
          def stale
            if (p = Person.find_by(id: 1)) && (p = unknown)
              p.name
            end
          end
          def modified(p)
            return unless p
            p = false if condition
            p.name
          end
          def fallback(p)
            p || display(p)
          end
          def negative(p)
            return if !p
            p.size
          end
          def both(p)
            show(p) if p.nil?
            p && show(p)
          end
          def untrusted
            if p = Custom.find_by(id: 1)
              p.name
            end
          end
          def bang
            if p = Person.find_by!(id: 1)
              p.name
            end
          end
          def joined(p)
            if p
              show(p)
            end
            show(p)
          end
        end
      CODE
      result = VerifiedChanges::Truthiness.new.check(root)
      rows = result[:details].group_by { _1[:method] }
      %i[early compound lookup].each do |name|
        row = rows.fetch(name).first
        assert_equal :record, row[:outcome]
        assert_equal "Person", row[:finder][:model]
      end
      assert_equal 4, result[:record_reads]
      %i[modified fallback].each { |name| assert_empty rows.fetch(name).first[:reads] }
      assert_empty rows.fetch(:stale).find { _1[:finder] }.fetch(:reads)
      refute rows.fetch(:stale).any? { _1[:outcome] == :record }
      %i[bang untrusted negative joined].each do |name|
        row = rows.fetch(name).first
        assert_equal :truthy, row[:outcome]
        assert_equal 1, row[:reads].size
      end
      assert_equal result[:previous] + result[:added], result[:combined]
    end
  end

  def test_wrong_branch_and_reassignment
    code = <<~LEAN
      import Truthiness
      def miss := Truthiness.finder 1 ⟨false, false, 0, []⟩ (by decide)
      def stale := Truthiness.finder 1 ⟨false, true, 0, [0]⟩ (by decide)
    LEAN
    models = VerifiedChanges::MethodInputs::MODELS + ["NilGuard", VerifiedChanges::Truthiness::FLOW, "Truthiness"]
    error = assert_raises(RuntimeError) { Constructor.verify(code, models: models) }
    assert_includes error.message, "false"
  end
end
