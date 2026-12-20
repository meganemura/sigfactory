# frozen_string_literal: true

require "minitest/autorun"
require_relative "changes_replay"

class ChangesTest < Minitest::Test
  def audit(body)
    Dir.mktmpdir do |dir|
      Dir.mkdir("#{dir}/app")
      File.write("#{dir}/app/models.rb", <<~RB)
        class DocMethod < ActiveRecord::Base
          include ActiveRecord::CounterCache
        end
        class User < ActiveRecord::Base
          validates :github, presence: true
          #{body}
        end
      RB
      ReaderAudit.issues(dir)
    end
  end

  def test_lookup
    assert_empty audit("def github_url = nil")
    ["def github = 1", "attr_reader :github", "alias github id", "include Helpers",
     "define_method(:github) { 1 }", "end; class User"].each do |body|
      assert_equal ["User#github"], audit(body).keys
    end
  end

  def test_destructive_call_is_not_necessarily_nil
    assert_nil (+"abc").gsub!(/[^a-zA-Z0-9_]/, "-")
    [nil, "", "abc", "a/b"].repeated_permutation(2) do |user, path|
      text = "#{user}-update-docs-#{path}-for-pr"
      assert_equal text.gsub(/[^a-zA-Z0-9_]/, "-"), text.gsub!(/[^a-zA-Z0-9_]/, "-")
    end
  end

  def test_paths
    causes = ChangesReplay::EDITS.values.to_h { [_1.last, "changed"] }
    report = Changes.result(:invalidated, causes)
    assert_equal 4, report[:recheck_paths].length
    assert_includes report[:recheck_paths], ["DocMethod#path", "doc_path keyword", "show call", "@branch"]
    assert report[:recheck_paths].all? { _1.last == "@branch" }
  end
end
