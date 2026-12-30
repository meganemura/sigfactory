# frozen_string_literal: true

require "test_helper"
require_relative "shop_diagnostics"

# The shop with an RBS collection installed: the same commands, type checked
# against the collection's signatures of Rails. These skip until the
# collection is installed under test/fixture/collection;
# SIGFACTORY_COLLECTION=required turns the skip into a failure.
class CollectedShopTest < Minitest::Test
  # With the collection's signatures, Steep also refuses the lambda a
  # scope of the concern runs on the including model's relation.
  STEEP = <<~TEXT
    #{ShopDiagnostics::ROUTE}
    app/models/concerns/labelled.rb:8:30: [error] Type `singleton(::ApplicationRecord)` does not have method `order`
  TEXT

  def setup = Shop::Collection.require!(self)

  # The kept facts are the ones the booted shop gives once it has the
  # collection's two files and the collection installed.
  def test_the_booted_shop_with_the_collection_gives_the_kept_facts
    Shop.ruby!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      Shop::Collection.name_in(dir)
      status, out, err = Shop.sigfactory(dir, "facts", "--json")
      assert_equal [0, ""], [status, err]
      assert_equal Shop::Collection.facts.to_json, out
      # rbs reads the app with the same request, so it writes the same facts.
      FileUtils.rm(File.join(dir, ".sigfactory/facts.json"))
      assert_equal [0, ""], Shop.sigfactory(dir, "rbs").values_at(0, 2)
      assert_equal Shop.facts_files(File.join(Shop::Collection.dir, ".sigfactory")), Shop.facts_files(File.join(dir, ".sigfactory"))
    end
  end

  def test_the_signatures_validate_against_the_collection
    Dir.mktmpdir do |dir|
      Shop.copy(dir, collection: true)
      assert_equal "", Shop.validation(dir)
    end
  end

  # An app that keeps its collection gets the same words for each planted
  # mistake, and one more diagnostic from the signatures of Rails.
  def test_check_names_each_planted_mistake_as_it_does_with_no_collection
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true, collection: true)
      assert_equal [0, Shop.not_confirmed(STEEP), "0 diagnostics, 2 not confirmed\n"], Shop.sigfactory(dir, "check", "--frozen")

      File.write(File.join(dir, "app/services/planted.rb"), ShopDiagnostics::PLANTED)
      File.write(File.join(dir, "sig/planted.rbs"), ShopDiagnostics::PLANTED_RBS)
      assert_equal [1, <<~TEXT, "3 diagnostics, 4 not confirmed\n"], Shop.sigfactory(dir, "check")
        app/services/planted.rb:5:16: [error] Order has no column nte. Did you mean note? #{ShopDiagnostics::ORDER_COLUMNS}
        app/services/planted.rb:8:19: [error] Customer has no column nmae. Did you mean name? (columns: id, name, email, preferences, settings, invite_token, created_at, updated_at)
        app/services/planted.rb:9:28: [error] Order has no column totl. Did you mean total? #{ShopDiagnostics::ORDER_COLUMNS}

        Not confirmed (4): sigfactory found no evidence of its own that these are faults.
        #{STEEP.chomp}
        app/services/planted.rb:6:39: [error] Order.customer_id takes Customer::Id, Integer, or String, not Order::Id.
        app/services/planted.rb:7:22: [error] LineItem has no association ordr. Did you mean order? (associations: order)
      TEXT
    end
  end

  # With a collection, a class of a standard library that RBS ships
  # signatures for is the Steepfile's to name, so sigfactory writes no shape
  # for it and says which library to add.
  def test_a_class_of_a_standard_library_is_left_to_the_steepfile
    Shop.ruby!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true, collection: true)
      File.write(File.join(dir, "app/services/carrier_link.rb"), "require \"net/http\"\n\nclass CarrierLink < Net::HTTP\nend\n")
      assert_equal [0, "wrote sig/sigfactory/carrier_link.rbs\n", ""], Shop.sigfactory(dir, "rbs")
      status, out, err = Shop.sigfactory(dir, "untyped")
      assert_equal [0, ""], [status, err]
      assert_includes out, <<~TEXT
        CarrierLink superclass Net::HTTP: the signatures the app reads do not declare Net::HTTP, so sigfactory leaves it out
          fix: add library "net-http" to the Steepfile's target; RBS ships its signatures
      TEXT
    end
  end

  # Dropping the collection changes what the facts were read with, so the
  # next check boots the app again and writes the facts and the signatures
  # the shop with no collection has.
  def test_an_app_that_drops_its_collection_is_read_again
    Shop.ruby!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true, collection: true)
      [*Shop::Collection::FILES, ".gem_rbs_collection"].each { FileUtils.rm_f(File.join(dir, _1)) }
      assert_equal [0, Shop.not_confirmed(ShopDiagnostics::STEEP), "0 diagnostics, 1 not confirmed\n"], Shop.sigfactory(dir, "check")
      signatures = ->(root) { Dir.glob("sig/sigfactory/**/*.rbs", base: root).sort.to_h { [_1, File.read(File.join(root, _1))] } }
      assert_equal signatures.call(Shop::DIR), signatures.call(dir)
      assert_equal Shop.facts_files(File.join(Shop.dir, ".sigfactory")), Shop.facts_files(File.join(dir, ".sigfactory"))
    end
  end

  def test_check_without_the_collection_says_so_and_checks_nothing
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true, collection: true)
      File.delete(File.join(dir, ".gem_rbs_collection"))
      assert_equal [2, "", "sigfactory: the RBS collection is not installed; run bundle exec rbs collection install\n"], Shop.sigfactory(dir, "check")
    end
  end

  # A gem whose own signatures declare Ractor a module, as an unfinished
  # `bundle gem` template does, keeps every signature from loading.
  def test_a_gem_that_declares_a_core_name_again_is_named_with_the_way_out
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true, collection: true)
      collection = File.join(dir, ".gem_rbs_collection")
      File.delete(collection)
      FileUtils.mkdir_p(File.join(collection, "stray/1.0"))
      Dir.children(Shop::Collection::INSTALLED).each { File.symlink(File.join(Shop::Collection::INSTALLED, _1), File.join(collection, _1)) }
      File.write(File.join(collection, "stray/1.0/stray.rbs"), "module Ractor\nend\n")
      lock = File.join(dir, "rbs_collection.lock.yaml")
      locked = YAML.load_file(lock)
      source = locked.fetch("gems").find { _1["name"] == "activesupport" }.fetch("source")
      stray = { "name" => "stray", "version" => "1.0", "source" => source.dup }
      locked["gems"] << stray
      File.write(File.join(collection, "stray/1.0/.rbs_meta.yaml"), YAML.dump(stray))
      File.write(lock, YAML.dump(locked))

      core = File.join(Gem.loaded_specs.fetch("rbs").full_gem_path, "core/ractor.rbs")
      assert_equal [2, "", "sigfactory: the gem stray and Ruby's own signatures both declare ::Ractor (#{collection}/stray/1.0/stray.rbs:1, #{core}:207), " \
                           "so the signatures cannot load; to leave stray's out, list it under gems: in rbs_collection.yaml with ignore: true and run rbs collection install\n"],
                   Shop.sigfactory(dir, "check")
    end
  end
end
