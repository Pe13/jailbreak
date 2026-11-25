/* Asks the Xios app for its iOS Passwords sheet (PasswordsViewController.swift). */
#include <notify.h>
#include <stdio.h>

int main(void)
{
    uint32_t status = notify_post("com.max.xios.passwords");
    if (status != NOTIFY_STATUS_OK)
        fprintf(stderr, "xios-passwords: notify_post failed (%u)\n", status);
    return status != NOTIFY_STATUS_OK;
}
