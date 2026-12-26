# Plugin test helper.
#
# Redmine provides the Rails test base class and the core fixtures. Coverage
# tooling is optional: the plugin must not require gems that Redmine does not
# ship.
if ENV['COVERAGE']
  begin
    require 'simplecov'
    SimpleCov.start { add_filter '/test/' }
  rescue LoadError
    warn 'simplecov is not installed; running without coverage'
  end
end

require File.expand_path('../../../../test/test_helper', __FILE__)
