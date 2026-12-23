# Synthetic Shop facts, generated Grape endpoint overloads, real checker diagnostics.
require "test_helper"

class PresentedColumns < Minitest::Test
  def test_present
    read = Sigfactory::Facts::EntityRead.new(name: "nmae", using: nil, type: nil, record: false)
    entity = Sigfactory::Facts::Entity.new(name: "OrderEntity", superclass: "Grape::Entity", reason: nil, reads: [read])
    endpoints = Sigfactory::Facts::Endpoints.new(
      helpers: [Sigfactory::Facts::EndpointHelpers.new(modules: [], defined_methods: [])],
      places: [Sigfactory::Facts::EndpointPlace.new(path: "app/api/orders_api.rb", line: 3, helpers: 0)],
      files: ["app/api/orders_api.rb"], scopes: [], inputs: [], answering: [], entities: [entity])
    facts = Shop.facts.with(endpoints: endpoints)
    base = <<~RBS
      module Grape
        class Endpoint
        end
        class Entity
        end
      end
      class OtherEntity < Grape::Entity
      end
      class OrderEntity < Grape::Entity
      end
    RBS
    generated = Dir.mktmpdir do |dir|
      Shop.app_signatures.merge("sig/grape.rbs" => base).each { Probe.write(dir, _1, _2) }
      declared = Sigfactory::Declarations.read(dir, [Shop.library])
      Sigfactory::Signatures.of(facts, declared, Shop.outlines).fetch("_endpoints.rbs")
    end
    source = <<~SRC
      module Grape
        class Endpoint
          def read(order)
            "a"; present order, with: OrderEntity
            "あ"; present order, with: OrderEntity
            "#{"あ" * 16}"; present nil, with: OrderEntity; present order, with: OtherEntity
            "#{"a" * 16}"; present nil, with: OrderEntity; present order, with: OtherEntity
          end
        end
      end
    SRC
    observed = {}
    Dir.mktmpdir do |dir|
      File.write(File.join(dir,"Steepfile"),"target :app do\n  check 'a.rb'\n  signature 'a.rbs'\nend\n")
      File.write(File.join(dir,"a.rb"), source)
      File.write(File.join(dir,"a.rbs"),base + "\nclass Order\nend\nclass Grape::Endpoint\n  def read: (Order) -> void\nend\nclass OpenStruct\nend\n" + generated)
      [Sigfactory::Project,Sigfactory::ScarpProject].each do |klass|
        pr = klass.new(dir)
        pr.reading([])
        found = pr.diagnostics(["a.rb"])
        assert_equal [4,5,6,7], found.map { |d,_| d.line }, klass.name
        assert found.all? { |d,_| d.id == "Ruby::UnresolvedOverloading" }
        # Only a diagnostic-filter control. Production should keep original display columns.
        if ENV["BYTE_CONTROL"] == "1"
          found = found.map do |d, call|
            prefix = source.lines.fetch(d.line - 1)[0, d.column]
            [d.with(column: prefix.bytesize), call]
          end
        end
        kept = Sigfactory::Presented.of(found, source, Sigfactory::Signatures.entity_reads(facts), facts, -> { Set.new })
        observed[klass.name] = kept.map { |d,_| d.line }
        p [klass.name, kept.map { |d,_| [d.line, d.message] }]
      end
    end
    # Only the first two lines pass an Order to OrderEntity.
    assert_equal observed.transform_values { [4, 5] }, observed
  end
end
