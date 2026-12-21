# frozen_string_literal: true

require "minitest/autorun"
require_relative "association_targets"

class AssociationTargetsTest < Minitest::Test
  Probe = VerifiedChanges::AssociationTargets

  def test_options
    parse = ->(options) { Prism.parse("has_many :books, #{options}").value.statements.body.first }
    opt = "dependent: :restrict_with_exception"
    assert Probe.restricted?(parse.call(opt))
    refute Probe.restricted?(parse.call("#{opt}, class_name: 'Other'"))
    assert_equal "links", Probe.through(parse.call("through: :links, #{opt}"))
    assert_nil Probe.through(parse.call("through: :links, source: :other, #{opt}"))
    assert_nil Probe.through(parse.call("through: dynamic, #{opt}"))
  end

  def test_unique_chain
    edges = [
      { owner: "Shelf", kind: :has_many, name: "books", via: "links" },
      { owner: "Shelf", kind: :has_many, name: "links", type: true, target: "Link", projected: true },
      { owner: "Link", kind: :belongs_to, name: "book", type: true, target: "Book" },
      { owner: "Book", kind: :has_many, name: "pages", type: true, target: "Page", projected: true }
    ]
    query = ->(es) { Probe.route(Probe.expand(es), %i[books pages], :Page) }
    assert_equal :conditional, query.call(edges)
    assert_equal :unknown_root, query.call(edges + [edges[2]])
    assert_equal :unknown_child, query.call(edges.take(3))
    assert_equal :other_model, query.call(edges.take(3) + [edges.last.merge(target: "Other")])
  end
end
