# frozen_string_literal: true

require_relative "init_fixture"

# A project with its own collection, whether installed or still missing.
class InitCollectionTest < Minitest::Test
  include InitFixture

  # The standard libraries the app leans on are known once the app is
  # read, so a Steepfile init wrote then reads them, and no class of one
  # is left untyped. With a collection, the one to add is the one its lock
  # does not name.
  def test_a_steepfile_init_writes_reads_the_standard_libraries_the_app_leans_on
    Shop::Collection.require!(self)
    Dir.mktmpdir do |dir|
      bare(dir, collection: true)
      File.write(File.join(dir, "app/services/carrier_link.rb"), "require \"net/http\"\n\nclass CarrierLink < Net::HTTP\nend\n")
      status, out, = Shop.sigfactory(dir, "init")
      assert_equal 0, status
      assert_includes out, %(wrote Steepfile\nwrote config/sigfactory.rb\nadded library "net-http" to Steepfile\n)
      assert_equal Sigfactory::Init.steepfile(%w[app], %w[net-http]), File.read(File.join(dir, "Steepfile"))
      assert_includes File.read(File.join(dir, "sig/sigfactory/carrier_link.rbs")), "class ::CarrierLink < ::Net::HTTP"
      status, out, = Shop.sigfactory(dir, "untyped")
      assert_equal 0, status
      refute_includes out, "net-http"
    end
  end

  # An app that keeps a collection gets its first check against it: the
  # Rails signatures declare the gems' classes, so sigfactory writes far
  # fewer files, and init leaves the collection's files as they are.
  def test_an_app_with_a_collection_gets_its_first_check_and_a_second_run_writes_nothing
    Shop::Collection.require!(self)
    Dir.mktmpdir do |dir|
      bare(dir, collection: true)
      status, out, err = Shop.sigfactory(dir, "init")
      assert_equal [0, <<~TEXT + NEXT, "0 diagnostics (33 in the baseline)\n"], [status, out, diagnostics(err)]
        wrote Steepfile
        wrote config/sigfactory.rb
        wrote .sigfactory/facts.json (8 models)
        wrote #{written(dir)} files in sig/sigfactory
        wrote .sigfactory/baseline.json

        Commit Steepfile, config/sigfactory.rb, .sigfactory/, and sig/sigfactory/.
      TEXT
      assert_operator written(dir), :<, 100
      assert_equal Sigfactory::Init.steepfile(%w[app]), File.read(File.join(dir, "Steepfile"))
      assert_equal <<~RUBY, File.read(File.join(dir, "config/sigfactory.rb"))
        # frozen_string_literal: true

        # sigfactory loads this file when it boots the app to read its models.
        # An attribute type of the app's own reads and takes Ruby types that
        # sigfactory cannot know, so this file declares them.
        # sigfactory does not know these: fill in the classes and uncomment each line.
        # Sigfactory.attribute_type "Money::Type", reads: <class a read returns>, writes: [<classes an assignment accepts>]
        # Sigfactory.attribute_type "TypedId::Type", reads: <class a read returns>, writes: [<classes an assignment accepts>]
        # Sigfactory.attribute_type "UpcaseString", reads: <class a read returns>, writes: [<classes an assignment accepts>]
      RUBY
      assert_equal 33, Sigfactory::Workspace.new(dir).baseline&.size
      assert_equal [0, "", "0 diagnostics (33 in the baseline)\n"], Shop.sigfactory(dir, "check", "--frozen")

      before = tree(dir)
      status, out, err = Shop.sigfactory(dir, "init")
      assert_equal [0, <<~TEXT + NEXT, "0 diagnostics (33 in the baseline)\n"], [status, out, diagnostics(err)]
        Steepfile is already there
        config/sigfactory.rb is already there
        .sigfactory/facts.json is up to date
        sig/sigfactory is up to date
        .sigfactory/baseline.json is already there

        Commit Steepfile, config/sigfactory.rb, .sigfactory/, and sig/sigfactory/.
      TEXT
      assert_equal before, tree(dir)
    end
  end

  # A collection of the app's own that is not installed stays the app's to
  # install: that reaches the network, and init does not. It says which
  # command to run, writes what needs no collection, and keeps no baseline
  # of a check that could not read the gems' signatures.
  def test_a_collection_that_is_not_installed_is_left_to_the_app
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      bare(dir, collection: true)
      FileUtils.rm_f(File.join(dir, "rbs_collection.lock.yaml"))
      FileUtils.rm_f(File.join(dir, ".gem_rbs_collection"))
      status, out, err = Shop.sigfactory(dir, "init")
      assert_equal [1, <<~TEXT + NEXT], [status, out]
        wrote Steepfile
        wrote config/sigfactory.rb
        wrote .sigfactory/facts.json (6 models)
        wrote 47 files in sig/sigfactory
        skipped .sigfactory/baseline.json: rbs_collection.lock.yaml is missing; once that is fixed, run sigfactory baseline

        Commit Steepfile, config/sigfactory.rb, .sigfactory/, and sig/sigfactory/.
      TEXT
      assert_equal "sigfactory: rbs_collection.lock.yaml is missing; run bundle exec rbs collection install, then sigfactory baseline\n", diagnostics(err)
      assert_equal Sigfactory::Init.steepfile(%w[app]), File.read(File.join(dir, "Steepfile"))
      refute File.exist?(File.join(dir, "rbs_collection.lock.yaml"))
      refute File.exist?(File.join(dir, Sigfactory::Workspace::BASELINE))
    end
  end
end
