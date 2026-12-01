<!--
  Copyright (C) 2026 Nethesis S.r.l.
  SPDX-License-Identifier: GPL-3.0-or-later
-->
<template>
  <cv-grid fullWidth>
    <cv-row>
      <cv-column class="page-title">
        <h2>{{ $t("rsync.title") }}</h2>
      </cv-column>
    </cv-row>
    <cv-row v-if="isRouteMissing">
      <cv-column>
        <NsInlineNotification
          kind="warning"
          :title="$t('settings.no_route_title')"
          :description="$t('rsync.no_route_description')"
          :actionLabel="$t('rsync.go_to_settings')"
          @action="goToAppPage(instanceName, 'settings')"
          :showCloseButton="false"
        />
      </cv-column>
    </cv-row>
    <cv-row v-if="error.getConfiguration">
      <cv-column>
        <NsInlineNotification
          kind="error"
          :title="$t('action.get-configuration')"
          :description="error.getConfiguration"
          :showCloseButton="false"
        />
      </cv-column>
    </cv-row>
    <cv-row>
      <cv-column>
        <cv-tile light>
          <cv-form @submit.prevent="configureModule">
            <p class="mg-bottom section-text">
              {{ $t("rsync.description") }}
            </p>
            <cv-text-area
              :label="$t('rsync.ssh_authorized_keys')"
              v-model="sshAuthorizedKeys"
              :helper-text="$t('rsync.ssh_authorized_keys_helper')"
              :invalid-message="$t(error.ssh_authorized_keys)"
              :disabled="stillLoading || !canSave"
              :rows="4"
              class="mg-bottom maxwidth"
              ref="ssh_authorized_keys"
            />
            <NsTextInput
              :label="$t('rsync.ssh_port')"
              :value="String(sshPort)"
              :helper-text="$t('rsync.ssh_port_helper')"
              disabled
              class="mg-bottom maxwidth"
            />
            <div v-if="sshPort && configuredHost" class="mg-bottom">
              <div class="mg-bottom-sm">{{ $t("rsync.command") }}</div>
              <NsCodeSnippet light hideExpandButton>{{
                rsyncCommand
              }}</NsCodeSnippet>
            </div>
            <p v-else-if="!loading.getConfiguration" class="mg-bottom">
              {{ $t("rsync.configure_host_first") }}
            </p>
            <NsInlineNotification
              v-if="error.configureModule"
              kind="error"
              :title="$t('action.configure-module')"
              :description="error.configureModule"
              :showCloseButton="false"
            />
            <NsButton
              kind="primary"
              :icon="Save20"
              :loading="loading.configureModule"
              :disabled="stillLoading || !canSave"
              >{{ $t("settings.save") }}</NsButton
            >
          </cv-form>
        </cv-tile>
      </cv-column>
    </cv-row>
  </cv-grid>
</template>

<script>
import to from "await-to-js";
import { mapState } from "vuex";
import {
  QueryParamService,
  UtilService,
  TaskService,
  IconService,
  PageTitleService,
} from "@nethserver/ns8-ui-lib";

export default {
  name: "Rsync",
  mixins: [
    TaskService,
    IconService,
    UtilService,
    QueryParamService,
    PageTitleService,
  ],
  pageTitle() {
    return this.$t("rsync.title") + " - " + this.appName;
  },
  data() {
    return {
      q: {
        page: "rsync",
      },
      urlCheckInterval: null,
      configuredHost: "",
      isRouteConfigured: true,
      isFirstLoad: true,
      configuredUsername: "",
      sshPort: 0,
      sshAuthorizedKeys: "",
      loading: {
        getConfiguration: false,
        configureModule: false,
      },
      error: {
        getConfiguration: "",
        configureModule: "",
        ssh_authorized_keys: "",
      },
    };
  },
  computed: {
    ...mapState(["instanceName", "core", "appName"]),
    rsyncCommand() {
      return `rsync -av -e "ssh -p ${this.sshPort}" ${this.configuredUsername}@${this.configuredHost}:/ ./downloads/`;
    },
    // a clone or restore owns no route yet: saving would take the route of the source host
    isRouteMissing() {
      return !!this.configuredHost && !this.isRouteConfigured;
    },
    canSave() {
      return !!this.configuredHost && this.isRouteConfigured;
    },
    stillLoading() {
      return this.loading.getConfiguration || this.loading.configureModule;
    },
  },
  created() {
    this.getConfiguration();
  },
  beforeRouteEnter(to, from, next) {
    next((vm) => {
      vm.watchQueryData(vm);
      vm.urlCheckInterval = vm.initUrlBindingForApp(vm, vm.q.page);
    });
  },
  beforeRouteLeave(to, from, next) {
    clearInterval(this.urlCheckInterval);
    next();
  },
  methods: {
    async getConfiguration(onCompleted = this.getConfigurationCompleted) {
      this.loading.getConfiguration = true;
      this.error.getConfiguration = "";
      const taskAction = "get-configuration";
      const eventId = this.getUuid();
      this.core.$root.$once(
        `${taskAction}-aborted-${eventId}`,
        this.getConfigurationAborted
      );
      this.core.$root.$once(`${taskAction}-completed-${eventId}`, onCompleted);
      const res = await to(
        this.createModuleTaskForApp(this.instanceName, {
          action: taskAction,
          extra: {
            title: this.$t("action." + taskAction),
            isNotificationHidden: true,
            eventId,
          },
        })
      );
      const err = res[0];
      if (err) {
        console.error(`error creating task ${taskAction}`, err);
        this.error.getConfiguration = this.getErrorMessage(err);
        this.loading.getConfiguration = false;
        this.loading.configureModule = false;
        return;
      }
    },
    getConfigurationAborted(taskResult, taskContext) {
      console.error(`${taskContext.action} aborted`, taskResult);
      this.error.getConfiguration = this.$t("error.generic_error");
      this.loading.getConfiguration = false;
      this.loading.configureModule = false;
    },
    getConfigurationCompleted(taskContext, taskResult) {
      const config = taskResult.output;
      this.configuredHost = config.host;
      this.configuredUsername = config.admin_username || "admin";
      this.sshPort = config.ssh_port;
      this.sshAuthorizedKeys = config.ssh_authorized_keys;
      this.isRouteConfigured = config.route_configured;
      this.loading.getConfiguration = false;
      if (this.isFirstLoad && this.canSave) {
        this.$nextTick(() => this.focusElement("ssh_authorized_keys"));
      }
      this.isFirstLoad = false;
    },
    configureModuleValidationFailed(validationErrors) {
      this.loading.configureModule = false;
      let focusAlreadySet = false;
      for (const validationError of validationErrors) {
        const param = validationError.parameter;
        if (param === "ssh_authorized_keys") {
          this.error[param] = this.$t("rsync." + validationError.error);
          if (!focusAlreadySet) {
            this.focusElement(param);
            focusAlreadySet = true;
          }
        } else {
          // other fields are sent unchanged, so show the problem in the form error
          this.error.configureModule = validationError.details
            ? validationError.details
            : this.$t("settings." + validationError.error);
        }
      }
    },
    configureModule() {
      if (!this.canSave) {
        return;
      }
      this.clearErrors(this);
      this.loading.configureModule = true;
      // configure-module resets absent fields: read them again right before sending,
      // so a change saved meanwhile from Settings is not reverted
      this.getConfiguration(this.sendKeys);
    },
    async sendKeys(taskContext, taskResult) {
      const config = taskResult.output;
      this.loading.getConfiguration = false;
      if (!config.route_configured) {
        this.isRouteConfigured = false;
        this.loading.configureModule = false;
        return;
      }
      const taskAction = "configure-module";
      const eventId = this.getUuid();
      this.core.$root.$once(
        `${taskAction}-aborted-${eventId}`,
        this.configureModuleAborted
      );
      this.core.$root.$once(
        `${taskAction}-validation-failed-${eventId}`,
        this.configureModuleValidationFailed
      );
      this.core.$root.$once(
        `${taskAction}-completed-${eventId}`,
        this.configureModuleCompleted
      );

      // no admin_password: the current one is kept
      const data = {
        host: config.host,
        lets_encrypt: config.lets_encrypt,
        admin_username: config.admin_username,
        ssh_authorized_keys: this.sshAuthorizedKeys,
        mail_notify: config.mail_notify,
        mail_to: config.mail_to,
        mail_from: config.mail_from,
        backup_downloads: config.backup_downloads,
      };

      const res = await to(
        this.createModuleTaskForApp(this.instanceName, {
          action: taskAction,
          data,
          extra: {
            title: this.$t("settings.instance_configuration", {
              instance: this.instanceName,
            }),
            description: this.$t("settings.configuring"),
            eventId,
          },
        })
      );
      const err = res[0];
      if (err) {
        console.error(`error creating task ${taskAction}`, err);
        this.error.configureModule = this.getErrorMessage(err);
        this.loading.configureModule = false;
        return;
      }
    },
    configureModuleAborted(taskResult, taskContext) {
      console.error(`${taskContext.action} aborted`, taskResult);
      this.error.configureModule = this.$t("error.generic_error");
      this.loading.configureModule = false;
    },
    configureModuleCompleted() {
      this.loading.configureModule = false;
      this.getConfiguration();
    },
  },
};
</script>

<style scoped lang="scss">
@import "../styles/carbon-utils";
.mg-bottom {
  margin-bottom: $spacing-06;
}

.mg-bottom-sm {
  margin-bottom: $spacing-03;
}

.section-text {
  max-width: 38rem;
}

.maxwidth {
  max-width: 38rem;
}
</style>
