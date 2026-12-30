variables {
  before = "tests/before"
  today  = "2026-06-30"
}

run "it_lets_a_change_pass_that_loses_nothing" {
  command = plan

  variables {
    after = "tests/before"
  }

  assert {
    condition     = length(output.mistakes) == 0
    error_message = "Nothing was lost."
  }
}

run "it_refuses_to_lose_what_is_not_retired" {
  command = plan

  variables {
    after = "tests/deleted"
  }

  expect_failures = [output.mistakes]
}

run "it_refuses_to_move_a_component_to_another_place" {
  command = plan

  variables {
    after = "tests/moved"
  }

  expect_failures = [output.mistakes]
}

run "it_lets_a_file_go_after_its_last_day_and_a_project_change_its_name" {
  command = plan

  variables {
    after = "tests/expired"
  }

  assert {
    condition     = length(output.mistakes) == 0
    error_message = "What is over may go: ${join(" ", output.mistakes)}"
  }
}

run "it_keeps_a_file_until_its_last_day" {
  command = plan

  variables {
    after = "tests/expired"
    today = "2026-01-31"
  }

  expect_failures = [output.mistakes]
}
