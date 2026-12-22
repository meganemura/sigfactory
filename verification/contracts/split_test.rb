# frozen_string_literal: true

require "minitest/autorun"
require "open3"
require "tmpdir"
require_relative "split"
require_relative "build_gem"

class ContractSplitTest < Minitest::Test
  C = Sigfactory::Contracts

  def contract(name, method = name)
    member = C::Member.new(owner: "Paper", name: method, gem: "paper", path: "lib/paper.rb",
      shape: "()", type: "() -> ::String", defined_by: nil, statement: nil, reads: nil,
      reaches: nil, writers: [], generator: nil, expands: nil)
    C::Contract.new(name: "paper/#{name}: Paper##{method}", premises: [], typed: [member], guards: [], assumed: [])
  end

  def reviews(names)
    { "form" => { "name" => "tree-1", "prism" => "example" } }.merge(
      names.to_h { |name| ["paper lib/paper.rb Paper##{name}@0", { "claim" => name }] }
    )
  end

  def git(*args)
    out, status = Open3.capture2e("git", "-c", "user.name=Fixture", "-c", "user.email=fixture@example.org",
                                 "-c", "commit.gpgsign=false", *args, chdir: @root)
    assert status.success?, out
  end

  def test_two_branches_add_independent_contracts_for_one_gem
    Dir.mktmpdir do |dir|
      @root = dir
      lib = File.join(dir, "lib/sigfactory/contracts")
      locks = File.join(dir, "verification/metrics/premises.lock")
      [lib, locks].each { FileUtils.mkdir_p(File.dirname(_1)) }
      File.write("#{lib}.json", C.dump([contract("fold")]))
      File.write("#{locks}.json", JSON.generate(reviews(["fold"])))
      ContractSplit.run(dir)
      File.unlink("#{lib}.json", "#{locks}.json")
      git("init", "-b", "base")
      git("add", ".")
      git("commit", "-m", "base")
      %w[ink ink_pad].each do |name|
        git("checkout", "-b", name, "base")
        names = ["fold", name]
        ContractFiles.write(lib, ContractFiles.contracts(C.dump(names.map { contract(_1) })))
        ContractFiles.write(locks, ContractFiles.reviews(reviews(names)))
        git("add", ".")
        git("commit", "-m", name)
      end
      git("merge", "--no-edit", "ink")
      all = %w[fold ink ink_pad]
      assert_equal C.dump(all.map { contract(_1) }), C.dump(C.decode(C.rows(lib)))
      assert_equal reviews(all), ContractFiles.read_reviews(locks)
      assert_equal reviews(all).keys, ContractFiles.read_reviews(locks).keys
      assert_equal 3, Dir.glob("#{lib}/paper/*.json").size
    end
  end

  def test_invalid_input_does_not_shadow_the_original_files
    Dir.mktmpdir do |dir|
      lib = File.join(dir, "lib/sigfactory/contracts")
      locks = File.join(dir, "verification/metrics/premises.lock")
      [lib, locks].each { FileUtils.mkdir_p(File.dirname(_1)) }
      File.write("#{lib}.json", C.dump([contract("fold"), contract("copy", "fold")]))
      File.write("#{locks}.json", JSON.generate(reviews(["fold"])))
      assert_raises(C::Invalid) { ContractSplit.run(dir) }
      refute File.exist?(lib)
      refute File.exist?(locks)
      assert File.file?("#{lib}.json")
      assert File.file?("#{locks}.json")
    end
  end

  def test_package_uses_the_same_rows_without_writing_a_combined_file_in_the_source
    Dir.mktmpdir do |root|
      text = C.dump([contract("ink"), contract("ink_pad")])
      dir = File.join(root, ContractGem::DIRECTORY)
      files = ContractFiles.contracts(text)
      ContractFiles.write(dir, files)
      spec = Gem::Specification.new do |gem|
        gem.name = "fixture-contracts"
        gem.version = "1.0.0"
        gem.summary = "Contract fixture"
        gem.authors = ["Fixture"]
        gem.files = Dir.glob("lib/**/*.json", base: root)
      end
      capture_io { ContractGem.build(spec, root) }
      package = Gem::Package.new(File.join(root, spec.file_name))
      assert_equal ["lib/sigfactory/contracts.json"], package.contents
      installed = File.join(root, "installed")
      package.extract_files(installed)
      assert_equal text, File.read(File.join(installed, "lib/sigfactory/contracts.json"))
      refute File.exist?("#{dir}.json")
      assert ContractFiles.matches?(dir, files)
    end
  end

  def test_validation_spans_files
    Dir.mktmpdir do |dir|
      docs = ContractFiles.contracts(C.dump([contract("fold"), contract("other", "fold")]))
      ContractFiles.write(dir, docs)
      assert_raises(C::Invalid) { C.decode(C.rows(dir)) }
      docs.delete("paper/other.json")
      refute ContractFiles.matches?(dir, docs)
      ContractFiles.write(dir, docs)
      assert ContractFiles.matches?(dir, docs)
      assert_equal 1, C.decode(C.rows(dir)).size
      File.rename("#{dir}/paper/fold.json", "#{dir}/paper/other.json")
      assert_raises(C::Invalid) { C.rows(dir) }
    end
  end

  def test_mixed_forms_and_unsafe_paths_are_refused
    Dir.mktmpdir do |dir|
      files = ContractFiles.reviews(reviews(%w[fold ink]))
      files[files.keys.first] = files.values.first.sub("tree-1", "other")
      ContractFiles.write(dir, files)
      assert_raises(ArgumentError) { ContractFiles.read_reviews(dir) }
      assert_raises(ArgumentError) { ContractFiles.reviews(reviews([]).merge("../x p name" => {})) }
      assert_raises(ArgumentError) { ContractFiles.contracts(C.dump([contract("../escape")])) }
    end
  end
end
