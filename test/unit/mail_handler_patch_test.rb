require File.expand_path('../../test_helper', __FILE__)

class MailHandlerPatchTest < ActiveSupport::TestCase
  fixtures :all

  def setup
    @issue = Issue.find(1)
    @handler = MailHandler.allocate
  end

  def test_custom_field_value_returns_nil_for_unknown_field
    assert_nil @handler.send(:custom_field_value, @issue, 'does-not-exist')
  end

  def test_custom_field_value_returns_nil_without_a_value
    create_field('copy-to')
    assert_nil @handler.send(:custom_field_value, @issue, 'copy-to')
  end

  def test_custom_field_value_returns_the_stored_value
    field = create_field('copy-to')
    @issue.custom_values.create!(:custom_field => field, :value => 'cc@example.com')

    value = @handler.send(:custom_field_value, @issue.reload, 'copy-to')
    assert_equal 'cc@example.com', value.value
  end

  def test_custom_field_value_handles_a_nil_object
    assert_nil @handler.send(:custom_field_value, nil, 'owner-email')
  end

  private

  def create_field(name)
    CustomField.find_by(:name => name) || begin
      field = CustomField.new(:name => name, :field_format => 'string', :editable => true)
      field.type = 'IssueCustomField'
      field.save!
      field
    end
  end
end
