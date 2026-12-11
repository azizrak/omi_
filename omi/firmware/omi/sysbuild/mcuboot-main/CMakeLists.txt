# Only the MCUboot image may replace main. Never affect the pendant application.
file(REAL_PATH "${APPLICATION_SOURCE_DIR}" application_real)
file(REAL_PATH "${ZEPHYR_MCUBOOT_MODULE_DIR}/boot/zephyr" mcuboot_real)
if(NOT application_real STREQUAL mcuboot_real)
  message(FATAL_ERROR "CV1 MCUboot overlay loaded outside the MCUboot image: ${application_real} (expected ${mcuboot_real})")
endif()
include(${CMAKE_CURRENT_LIST_DIR}/../mcuboot-main.cmake)
