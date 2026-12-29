# frozen_string_literal: true

require "minitest/autorun"
require_relative "family"

class FamilyTest < Minitest::Test
  def trial(source, modes = [])
    tree = Prism.parse(source)
    assert tree.success?
    scanner = Chain::Family.new.initialize_mode(modes)
    scanner.scan(tree.value)
    scanner.build.close["m:::Shop#label"]
  end

  def test_all_candidates_must_agree
    code = <<~RUBY
      class Shop
        def label(item) = item.title
        def title = "tea"
      end
      class Sale
        def title = "coffee"
      end
    RUBY
    result = trial(code)
    assert_equal "::String", result.type
    assert_includes result.requires, :family_coverage
    refute trial(code.sub('"coffee"', "1"))
  end

  def test_arity_only_excludes_definite_mismatches
    code = <<~RUBY
      class Shop
        def label(item) = item.title(1)
        def title = "tea"
      end
    RUBY
    assert trial(code)
    refute trial(code, [:arity])
    result = trial(code.sub("def title =", "def title(x) ="), [:arity])
    assert_includes result.requires, :family_coverage
    assert trial(code.sub("def title =", "def title(*xs) ="), [:arity])
  end
end
