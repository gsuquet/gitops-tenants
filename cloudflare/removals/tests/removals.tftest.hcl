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

run "it_refuses_to_lose_a_resource_alone" {
  command = plan

  variables {
    after = "tests/without-resource"
  }

  expect_failures = [output.mistakes]
}

run "it_refuses_to_replace_a_component_by_a_resource_of_the_same_name" {
  command = plan

  variables {
    after = "tests/swapped"
  }

  expect_failures = [output.mistakes]
}

run "it_refuses_to_lose_a_project_that_is_retired_but_not_over" {
  command = plan

  variables {
    after = "tests/without-project"
  }

  expect_failures = [output.mistakes]
}

run "it_lets_a_project_go_after_its_last_day" {
  command = plan

  variables {
    after = "tests/without-project"
    today = "2027-01-01"
  }

  assert {
    condition     = length(output.mistakes) == 0
    error_message = "What is over may go: ${join(" ", output.mistakes)}"
  }
}

run "it_lets_a_file_be_repaired_that_could_not_be_read" {
  command = plan

  variables {
    before = "tests/broken"
    after  = "tests/repaired"
  }

  assert {
    condition     = length(output.mistakes) == 0
    error_message = "A repair loses nothing: ${join(" ", output.mistakes)}"
  }
}
