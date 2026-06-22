<template>
  <div>
    <div class="page-header">
      <h2>部件操作</h2>
      <p>自由选择业务对象，提交部件安装、拆卸、更换或退役申请，并由数据库事务作出最终判断。</p>
      <div class="snapshot-note">演示业务快照时间：{{ DEFAULT_AS_OF_TIME_LABEL }}</div>
    </div>

    <div class="operation-warning">
      <strong>真实写入与数据库裁决</strong>
      本页调用真实后端接口，最终由数据库存储过程、约束和触发器判断是否允许安装、拆卸、更换或退役。
      成功安装、拆卸、更换或退役会真实改变 <code>aviation_maintenance_demo</code>；如需恢复初始状态，请依次执行 demo reset、schema、seed 和 verify。
    </div>

    <section class="operation-section operation-presets-section">
      <div class="operation-section-heading">
        <div>
          <h3>快速填充演示场景</h3>
          <p>以下按钮只填充申请表，不会直接提交。填充后仍可自由修改，再由用户确认提交。</p>
        </div>
        <span class="badge badge-neutral">只填表，不执行接口</span>
      </div>
      <div class="scenario-grid operation-preset-grid">
        <article
          v-for="scenario in scenarios"
          :key="scenario.key"
          :class="['scenario-card', { 'scenario-card-selected': selectedScenarioKey === scenario.key }]"
        >
          <div class="scenario-card-header">
            <span class="scenario-index">{{ scenario.code }}</span>
            <h4>{{ scenario.title }}</h4>
          </div>
          <p>{{ scenario.description }}</p>
          <button class="btn btn-outline btn-sm" type="button" :disabled="submitLoading" @click="fillScenario(scenario)">
            {{ scenario.buttonText }}
          </button>
        </article>
      </div>
    </section>

    <section class="card operation-section">
      <div class="card-header">
        <span>自由安装申请</span>
        <span class="muted">POST /api/v1/operations/install</span>
      </div>

      <div v-if="referenceLoading" class="state-card">正在加载真实部件与飞机数据...</div>
      <div v-else-if="referenceError" class="alert alert-error">
        基础数据加载失败：{{ formatError(referenceError) }}
      </div>

      <div class="operation-form-layout">
        <form class="form-grid operation-request-form" @submit.prevent="submitInstall">
          <div class="form-group form-span-2">
            <label for="install-component">部件</label>
            <select id="install-component" v-model="payload.component_no" required :disabled="referenceLoading" @change="handleComponentChange">
              <option value="">请选择部件</option>
              <option v-for="component in components" :key="component.component_no" :value="component.component_no">
                {{ componentOptionLabel(component) }}
              </option>
            </select>
            <span class="field-help">保留所有状态的部件，便于将不合规申请真实提交给数据库验证。</span>
          </div>

          <div class="form-group">
            <label for="install-aircraft">飞机</label>
            <select id="install-aircraft" v-model="payload.aircraft_no" required :disabled="referenceLoading" @change="handleAircraftChange">
              <option value="">请选择飞机</option>
              <option v-for="aircraft in aircraft" :key="aircraft.aircraft_no" :value="aircraft.aircraft_no">
                {{ aircraftOptionLabel(aircraft) }}
              </option>
            </select>
          </div>

          <div class="form-group">
            <label for="install-operator">负责人</label>
            <select id="install-operator" v-model="payload.operator_no" required>
              <option v-for="operator in operators" :key="operator.operator_no" :value="operator.operator_no">
                {{ operator.operator_no }}｜{{ operator.name }}｜{{ operator.role }}
              </option>
            </select>
          </div>

          <div class="form-group">
            <label for="position-option">已记录或常用位置</label>
            <select id="position-option" v-model="positionSelection" :disabled="!payload.aircraft_no || previewLoading" @change="applyPositionSelection">
              <option value="">请选择位置</option>
              <option v-for="position in positionOptions" :key="position.code" :value="position.code">
                {{ positionOptionLabel(position) }}
              </option>
              <option value="__custom__">自定义位置</option>
            </select>
          </div>

          <div class="form-group">
            <label for="install-position">安装位置代码</label>
            <input
              id="install-position"
              v-model.trim="payload.position_code"
              required
              placeholder="例如 HYD-PUMP-R"
              @input="syncPositionSelection"
            />
            <span class="field-help">当前没有独立 position 表，可从装配记录选择，也可输入自定义位置。</span>
          </div>

          <div class="form-group">
            <label for="install-time">安装时间</label>
            <input id="install-time" v-model="payload.installed_at" type="datetime-local" required />
          </div>

          <div class="form-group form-span-2">
            <label for="install-reason">安装原因</label>
            <textarea id="install-reason" v-model.trim="payload.install_reason" rows="3" required></textarea>
          </div>

          <div class="form-actions form-span-2">
            <button class="btn btn-primary" type="submit" :disabled="submitLoading || referenceLoading">
              {{ submitLoading ? '数据库事务处理中...' : '提交安装申请' }}
            </button>
            <span class="form-action-note">前端不会因风险提示禁用申请，最终结果以数据库事务为准。</span>
          </div>
        </form>

        <aside class="operation-status-panel operation-preview-panel">
          <div class="operation-preview-heading">
            <h3>安装前状态预览</h3>
            <span v-if="previewLoading" class="muted">刷新中...</span>
          </div>
          <div v-if="previewError" class="inline-error">预览读取失败：{{ formatError(previewError) }}</div>
          <template v-else>
            <div class="detail-row">
              <span class="detail-label">部件当前状态</span>
              <span class="detail-value">
                <span :class="`badge ${statusClass(selectedComponent?.current_status)}`">
                  {{ selectedComponent?.current_status || '-' }}<template v-if="selectedComponent?.current_status">（{{ formatStatus(selectedComponent.current_status) }}）</template>
                </span>
              </span>
            </div>
            <div class="detail-row"><span class="detail-label">部件型号</span><span class="detail-value">{{ selectedComponent?.model_name || '-' }}</span></div>
            <div class="detail-row"><span class="detail-label">部件当前飞机</span><span class="detail-value">{{ selectedComponent?.current_aircraft_no || '未安装' }}</span></div>
            <div class="detail-row"><span class="detail-label">部件当前位置</span><span class="detail-value">{{ selectedComponent?.current_position_code || '-' }}</span></div>
            <div class="detail-row"><span class="detail-label">目标飞机状态</span><span class="detail-value">{{ selectedAircraft?.service_status || '-' }}</span></div>
            <div class="detail-row"><span class="detail-label">目标位置占用</span><span class="detail-value">{{ targetOccupant ? '已占用' : payload.position_code ? '未占用' : '-' }}</span></div>
            <div class="detail-row"><span class="detail-label">占用部件</span><span class="detail-value">{{ targetOccupant?.component_no || '-' }}</span></div>
            <div class="detail-row"><span class="detail-label">负责人</span><span class="detail-value">{{ selectedOperator ? `${selectedOperator.name} / ${selectedOperator.role}` : '-' }}</span></div>
          </template>

          <div :class="['operation-risk', `operation-risk-${riskAssessment.level}`]">
            <strong>{{ riskAssessment.title }}</strong>
            <p>{{ riskAssessment.message }}</p>
          </div>
          <p class="preview-disclaimer">以上是前端基于只读数据的风险提示，最终结果以后端数据库事务为准。</p>

        </aside>
      </div>

      <div v-if="result" :class="['operation-result', resultClass(result)]">
        <div class="operation-result-title">
          <strong>{{ result.success ? '安装成功' : '数据库已拒绝本次安装' }}</strong>
          <span>{{ result.success ? '数据库事务：已提交' : '数据库事务：未产生业务副作用' }}</span>
        </div>
        <div class="operation-result-grid">
          <span>HTTP {{ result.status || '-' }}</span>
          <code>{{ result.error_code || 'SUCCESS' }}</code>
          <span>{{ formatDateTime(result.occurred_at) }}</span>
        </div>
        <p v-if="result.businessConflict" class="operation-result-explanation">数据库业务规则已正确拦截该安装申请。</p>
        <p>{{ result.message }}</p>

        <div class="operation-result-summary">
          <div><span>部件</span><strong>{{ result.request.component_no }}</strong></div>
          <div><span>目标飞机 / 位置</span><strong>{{ result.request.aircraft_no }} / {{ result.request.position_code }}</strong></div>
          <div><span>负责人</span><strong>{{ result.request.operator_no }}</strong></div>
          <div><span>安装时间</span><strong>{{ formatDateTime(result.request.installed_at) }}</strong></div>
          <div v-if="result.data?.installation_id"><span>installation_id</span><strong>{{ result.data.installation_id }}</strong></div>
        </div>

        <div v-if="!result.success && result.sideEffectFree !== null" class="operation-side-effect-proof">
          <strong>{{ result.sideEffectFree ? '失败后状态复核通过' : '失败后状态需要人工复核' }}</strong>
          <span>{{ result.sideEffectFree ? '部件状态与目标位置占用均未改变。' : '只读复核结果与提交前不同，请查看证据。' }}</span>
        </div>
        <div v-if="result.success" class="alert alert-warning operation-reset-alert">
          demo 库已被真实改变。如需恢复本次安装前的演示状态，必须执行完整 reset、schema、seed、verify。
        </div>

        <details v-if="result.before || result.after">
          <summary>查看提交前后状态证据</summary>
          <div class="evidence-grid">
            <div><strong>提交前</strong><pre>{{ toJson(result.before) }}</pre></div>
            <div><strong>提交后</strong><pre>{{ toJson(result.after) }}</pre></div>
          </div>
        </details>
        <details v-if="result.details">
          <summary>查看后端错误详情</summary>
          <pre>{{ toJson(result.details) }}</pre>
        </details>
      </div>
    </section>

    <section class="card operation-section secondary-operation-section">
      <div class="card-header">
        <span>拆卸部件</span>
        <span class="muted">POST /api/v1/operations/remove</span>
      </div>

      <div class="operation-warning compact-operation-warning">
        <strong>真实拆卸事务</strong>
        先选择飞机，再从该飞机当前装配清单中选择要拆卸的部件。拆卸成功后，系统会关闭该部件当前安装区间，并按 <code>next_status</code> 更新部件状态。
      </div>

      <div class="operation-inline-presets">
        <span>快速填充，只填表：</span>
        <button v-for="scenario in removeScenarios" :key="scenario.key" class="btn btn-outline btn-sm" type="button" :disabled="removeSubmitting" @click="fillRemoveScenario(scenario)">
          {{ scenario.buttonText }}
        </button>
      </div>

      <div class="operation-form-layout">
        <form class="form-grid operation-request-form" @submit.prevent="submitRemove">
          <div class="form-group form-span-2">
            <label for="remove-aircraft">目标飞机 / 当前飞机</label>
            <select id="remove-aircraft" v-model="removeAircraftSelection" :disabled="removeCandidatesLoading" @change="handleRemoveAircraftChange">
              <option value="">查看全部当前装配飞机</option>
              <option v-for="item in removeAircraftOptions" :key="item.aircraft_no" :value="item.aircraft_no">
                {{ item.aircraft_no }}｜{{ item.aircraft_model || '型号未提供' }}｜当前装配 {{ item.installed_count }} 个部件
              </option>
            </select>
            <span class="field-help">该选择仅用于筛选当前装配清单，不会作为额外字段提交给拆卸接口。</span>
          </div>

          <div class="form-group form-span-2">
            <label for="remove-candidate">该飞机当前已安装部件</label>
            <select id="remove-candidate" v-model="removeCandidateSelection" :disabled="removeCandidatesLoading" @change="applyRemoveCandidate">
              <option value="">手动输入，或从当前飞机装配清单选择</option>
              <option v-for="component in filteredRemoveCandidates" :key="component.component_no" :value="component.component_no">
                {{ removeCandidateLabel(component) }}
              </option>
            </select>
          </div>

          <div class="form-group form-span-2">
            <label for="remove-component">部件编号 component_no</label>
            <input id="remove-component" v-model.trim="removePayload.component_no" required placeholder="可自由输入部件编号" @input="handleRemoveComponentInput" @blur="refreshRemovePreview" />
          </div>

          <div class="form-group">
            <label for="remove-time">拆卸时间 removed_at</label>
            <input id="remove-time" v-model="removePayload.removed_at" type="datetime-local" required />
          </div>

          <div class="form-group">
            <label for="remove-next-status">拆卸后状态 next_status</label>
            <select id="remove-next-status" v-model="removePayload.next_status" required>
              <option value="maintenance_pending">maintenance_pending（进入待维修）</option>
              <option value="available">available（恢复可用）</option>
            </select>
          </div>

          <div class="form-group">
            <label for="remove-operator">拆卸负责人 operator_no</label>
            <select id="remove-operator" v-model="removePayload.operator_no" required>
              <option v-for="operator in operators" :key="operator.operator_no" :value="operator.operator_no">
                {{ operator.operator_no }}｜{{ operator.name }}｜{{ operator.role }}
              </option>
            </select>
          </div>

          <div class="form-group form-span-2">
            <label for="remove-reason">拆卸原因 remove_reason</label>
            <textarea id="remove-reason" v-model.trim="removePayload.remove_reason" rows="3" required></textarea>
          </div>

          <div class="form-actions form-span-2">
            <button class="btn btn-primary" type="submit" :disabled="removeSubmitting">
              {{ removeSubmitting ? '数据库事务处理中...' : '提交拆卸申请' }}
            </button>
            <span class="form-action-note">风险提示不会禁用提交，非法拆卸仍交给数据库裁决。</span>
          </div>
        </form>

        <aside class="operation-status-panel operation-preview-panel">
          <div class="operation-preview-heading"><h3>拆卸前状态预览</h3><span v-if="removePreviewLoading" class="muted">刷新中...</span></div>
          <div v-if="removePreviewError" class="inline-error">预览读取失败：{{ formatError(removePreviewError) }}</div>
          <template v-else>
            <div class="detail-row"><span class="detail-label">部件状态</span><span class="detail-value">{{ removeComponentDetail?.current_status || '-' }}</span></div>
            <div class="detail-row"><span class="detail-label">当前飞机</span><span class="detail-value">{{ removeComponentDetail?.current_aircraft_no || '-' }}</span></div>
            <div class="detail-row"><span class="detail-label">当前位置</span><span class="detail-value">{{ removeComponentDetail?.current_position_code || '-' }}</span></div>
            <div class="detail-row"><span class="detail-label">部件型号</span><span class="detail-value">{{ removeComponentDetail?.model_name || '-' }}</span></div>
            <div class="detail-row"><span class="detail-label">本次安装开始</span><span class="detail-value">{{ formatDateTime(removeActiveInstallation?.installed_at) }}</span></div>
            <div class="detail-row"><span class="detail-label">目标拆卸时间</span><span class="detail-value">{{ formatDateTime(removePayload.removed_at) }}</span></div>
            <div class="detail-row"><span class="detail-label">负责人</span><span class="detail-value">{{ removeOperator?.name || '-' }}</span></div>
            <div class="detail-row"><span class="detail-label">拆卸原因</span><span class="detail-value">{{ removePayload.remove_reason || '-' }}</span></div>
          </template>
          <div :class="['operation-risk', `operation-risk-${removeRisk.level}`]"><strong>{{ removeRisk.title }}</strong><p>{{ removeRisk.message }}</p></div>
          <p class="preview-disclaimer">当前飞机和位置来自活动安装记录；最终结果以后端数据库事务为准。</p>
        </aside>
      </div>

      <div v-if="removeResult" :class="['operation-result', removeResultClass]">
        <div class="operation-result-title">
          <strong>{{ removeResult.success ? '拆卸成功' : '数据库已拒绝本次拆卸' }}</strong>
          <span>{{ removeResult.success ? '数据库事务：已提交' : '数据库事务：未产生业务副作用' }}</span>
        </div>
        <div class="operation-result-grid"><span>HTTP {{ removeResult.status || '-' }}</span><code>{{ removeResult.error_code || 'SUCCESS' }}</code><span>{{ formatDateTime(removeResult.occurred_at) }}</span></div>
        <p>{{ removeResult.message }}</p>
        <div class="operation-result-summary">
          <div><span>部件编号</span><strong>{{ removeResult.request.component_no }}</strong></div>
          <div><span>原飞机 / 位置</span><strong>{{ removeResult.before?.current_aircraft_no || '-' }} / {{ removeResult.before?.current_position_code || '-' }}</strong></div>
          <div><span>拆卸时间</span><strong>{{ formatDateTime(removeResult.request.removed_at) }}</strong></div>
          <div v-if="removeResult.data?.installation_id"><span>installation_id</span><strong>{{ removeResult.data.installation_id }}</strong></div>
        </div>
        <div v-if="!removeResult.success && removeResult.sideEffectFree !== null" class="operation-side-effect-proof"><strong>{{ removeResult.sideEffectFree ? '失败后状态复核通过' : '失败后状态需要人工复核' }}</strong><span>{{ removeResult.sideEffectFree ? '部件状态和原位置占用均未变化。' : '前后证据不一致，请检查数据库。' }}</span></div>
        <div v-if="removeResult.success" class="alert alert-warning operation-reset-alert">demo 库状态已改变。如需恢复初始演示状态，请执行完整 reset、schema、seed、verify。</div>
        <details v-if="removeResult.before || removeResult.after"><summary>查看提交前后状态证据</summary><div class="evidence-grid"><div><strong>提交前</strong><pre>{{ toJson(removeResult.before) }}</pre></div><div><strong>提交后</strong><pre>{{ toJson(removeResult.after) }}</pre></div></div></details>
        <details v-if="removeResult.details"><summary>查看后端错误详情</summary><pre>{{ toJson(removeResult.details) }}</pre></details>
      </div>
    </section>

    <section class="card operation-section secondary-operation-section">
      <div class="card-header">
        <span>更换部件</span>
        <span class="muted">POST /api/v1/operations/replace</span>
      </div>

      <div class="operation-warning compact-operation-warning">
        <strong>真实更换事务</strong>
        更换不是覆盖旧记录，而是在同一事务中关闭旧安装区间，并在原飞机、原位置新增新部件安装记录。普通更换要求新旧部件型号一致；最终由数据库更换事务强制校验。飞机和位置来自旧部件当前安装，仅作证据展示。
      </div>

      <div class="operation-inline-presets">
        <span>快速填充，只填表：</span>
        <button v-for="scenario in replacementScenarios" :key="scenario.key" class="btn btn-outline btn-sm" type="button" :disabled="replacementSubmitting" @click="fillReplacementScenario(scenario)">
          {{ scenario.buttonText }}
        </button>
      </div>

      <div class="operation-form-layout">
        <form class="form-grid operation-request-form" @submit.prevent="submitReplacement">
          <div class="form-group form-span-2">
            <label for="replacement-aircraft">目标飞机 / 当前飞机</label>
            <select id="replacement-aircraft" v-model="replacementAircraftSelection" :disabled="removeCandidatesLoading" @change="handleReplacementAircraftChange">
              <option value="">查看全部当前装配飞机</option>
              <option v-for="item in removeAircraftOptions" :key="item.aircraft_no" :value="item.aircraft_no">
                {{ item.aircraft_no }}｜{{ item.aircraft_model || '型号未提供' }}｜当前装配 {{ item.installed_count }} 个部件
              </option>
            </select>
          </div>

          <div class="form-group form-span-2">
            <label for="replacement-old-candidate">该飞机当前已安装的旧部件</label>
            <select id="replacement-old-candidate" v-model="replacementOldSelection" :disabled="removeCandidatesLoading" @change="applyReplacementOldCandidate">
              <option value="">手工输入，或从当前飞机装配清单选择</option>
              <option v-for="component in filteredReplacementOldCandidates" :key="component.component_no" :value="component.component_no">
                {{ replacementOldCandidateLabel(component) }}
              </option>
            </select>
          </div>

          <div class="form-group">
            <label for="replacement-old-component">旧部件编号 old_component_no</label>
            <input id="replacement-old-component" v-model.trim="replacementPayload.old_component_no" required @input="handleReplacementOldInput" @blur="refreshReplacementPreview" />
          </div>

          <div class="form-group">
            <label for="replacement-new-candidate">可用新部件候选</label>
            <select id="replacement-new-candidate" v-model="replacementNewSelection" :disabled="replacementCandidatesLoading" @change="applyReplacementNewCandidate">
              <option value="">手工输入，或选择 available 部件</option>
              <option v-for="component in sortedReplacementNewCandidates" :key="component.component_no" :value="component.component_no">
                {{ replacementNewCandidateLabel(component) }}
              </option>
            </select>
            <span class="field-help">与旧部件同型号的可用备件优先显示；仍允许手工输入非法对象交由数据库裁决。</span>
          </div>

          <div class="form-group form-span-2">
            <label for="replacement-new-component">新部件编号 new_component_no</label>
            <input id="replacement-new-component" v-model.trim="replacementPayload.new_component_no" required @input="handleReplacementNewInput" @blur="refreshReplacementPreview" />
          </div>

          <div class="form-group">
            <label for="replacement-time">更换时间 replaced_at</label>
            <input id="replacement-time" v-model="replacementPayload.replaced_at" type="datetime-local" required />
          </div>

          <div class="form-group">
            <label for="replacement-old-status">旧部件拆卸后状态 old_next_status</label>
            <select id="replacement-old-status" v-model="replacementPayload.old_next_status" required>
              <option value="maintenance_pending">maintenance_pending（进入待维修）</option>
              <option value="available">available（恢复可用）</option>
            </select>
          </div>

          <div class="form-group">
            <label for="replacement-removed-by">拆卸责任人 removed_by</label>
            <select id="replacement-removed-by" v-model="replacementPayload.removed_by" required>
              <option v-for="operator in operators" :key="operator.operator_no" :value="operator.operator_no">{{ operator.operator_no }}｜{{ operator.name }}｜{{ operator.role }}</option>
            </select>
          </div>

          <div class="form-group">
            <label for="replacement-installed-by">安装责任人 new_installed_by</label>
            <select id="replacement-installed-by" v-model="replacementPayload.new_installed_by" required>
              <option v-for="operator in operators" :key="operator.operator_no" :value="operator.operator_no">{{ operator.operator_no }}｜{{ operator.name }}｜{{ operator.role }}</option>
            </select>
          </div>

          <div class="form-group form-span-2">
            <label for="replacement-remove-reason">旧部件拆卸原因 remove_reason</label>
            <textarea id="replacement-remove-reason" v-model.trim="replacementPayload.remove_reason" rows="2" required></textarea>
          </div>

          <div class="form-group form-span-2">
            <label for="replacement-install-reason">新部件安装原因 new_install_reason</label>
            <textarea id="replacement-install-reason" v-model.trim="replacementPayload.new_install_reason" rows="2" required></textarea>
          </div>

          <div class="form-actions form-span-2">
            <button class="btn btn-primary" type="submit" :disabled="replacementSubmitting || replacementPreviewLoading">{{ replacementSubmitting ? '数据库事务处理中...' : '提交更换申请' }}</button>
            <span class="form-action-note">风险提示不会禁用提交，任一步骤失败应由数据库回滚整个更换事务。</span>
          </div>
        </form>

        <aside class="operation-status-panel operation-preview-panel">
          <div class="operation-preview-heading"><h3>更换前状态预览</h3><span v-if="replacementPreviewLoading" class="muted">刷新中...</span></div>
          <div v-if="replacementPreviewError" class="inline-error">预览读取失败：{{ formatError(replacementPreviewError) }}</div>
          <template v-else>
            <div class="detail-row"><span class="detail-label">旧部件状态</span><span class="detail-value">{{ replacementOldDetail?.current_status || '-' }}</span></div>
            <div class="detail-row"><span class="detail-label">旧部件飞机</span><span class="detail-value">{{ replacementOldDetail?.current_aircraft_no || '-' }}</span></div>
            <div class="detail-row"><span class="detail-label">旧部件位置</span><span class="detail-value">{{ replacementOldDetail?.current_position_code || '-' }}</span></div>
            <div class="detail-row"><span class="detail-label">旧部件型号代码</span><span class="detail-value">{{ replacementOldDetail?.model_code || '-' }}</span></div>
            <div class="detail-row"><span class="detail-label">旧部件型号名称</span><span class="detail-value">{{ replacementOldDetail?.model_name || '-' }}</span></div>
            <div class="detail-row"><span class="detail-label">本次安装开始</span><span class="detail-value">{{ formatDateTime(replacementOldInstallation?.installed_at) }}</span></div>
            <div class="detail-row"><span class="detail-label">新部件状态</span><span class="detail-value">{{ replacementNewDetail?.current_status || '-' }}</span></div>
            <div class="detail-row"><span class="detail-label">新部件型号代码</span><span class="detail-value">{{ replacementNewDetail?.model_code || '-' }}</span></div>
            <div class="detail-row"><span class="detail-label">新部件型号名称</span><span class="detail-value">{{ replacementNewDetail?.model_name || '-' }}</span></div>
            <div class="detail-row"><span class="detail-label">型号匹配结果</span><span class="detail-value">{{ replacementModelMatchLabel(replacementOldDetail, replacementNewDetail) }}</span></div>
            <div class="detail-row"><span class="detail-label">目标飞机 / 位置</span><span class="detail-value">{{ replacementOldDetail?.current_aircraft_no || '-' }} / {{ replacementOldDetail?.current_position_code || '-' }}</span></div>
            <div class="detail-row"><span class="detail-label">更换时间</span><span class="detail-value">{{ formatDateTime(replacementPayload.replaced_at) }}</span></div>
            <div class="detail-row"><span class="detail-label">责任人</span><span class="detail-value">{{ replacementPayload.removed_by }} / {{ replacementPayload.new_installed_by }}</span></div>
          </template>
          <div :class="['operation-risk', `operation-risk-${replacementRisk.level}`]"><strong>{{ replacementRisk.title }}</strong><p>{{ replacementRisk.message }}</p></div>
          <p class="preview-disclaimer">飞机和位置由旧部件活动安装记录解析，不作为额外请求字段提交。</p>
        </aside>
      </div>

      <div v-if="replacementResult" :class="['operation-result', replacementResultClass]">
        <div class="operation-result-title"><strong>{{ replacementResult.success ? '更换成功' : '数据库已拒绝本次更换' }}</strong><span>{{ replacementResult.success ? '数据库事务：已提交' : '数据库事务：未产生业务副作用' }}</span></div>
        <div class="operation-result-grid"><span>HTTP {{ replacementResult.status || '网络失败' }}</span><code>{{ replacementResult.error_code || 'SUCCESS' }}</code><span>{{ formatDateTime(replacementResult.occurred_at) }}</span></div>
        <p>{{ replacementResult.message }}</p>
        <div class="operation-result-summary">
          <div><span>旧部件</span><strong>{{ replacementResult.request.old_component_no }}</strong></div>
          <div><span>新部件</span><strong>{{ replacementResult.request.new_component_no }}</strong></div>
          <div><span>旧部件型号</span><strong>{{ replacementModelLabel(replacementResult.before?.old_component) }}</strong></div>
          <div><span>新部件型号</span><strong>{{ replacementModelLabel(replacementResult.before?.new_component) }}</strong></div>
          <div><span>型号校验结果</span><strong>{{ replacementModelMatchLabel(replacementResult.before?.old_component, replacementResult.before?.new_component) }}</strong></div>
          <div><span>原飞机 / 位置</span><strong>{{ replacementResult.before?.target_aircraft_no || '-' }} / {{ replacementResult.before?.target_position_code || '-' }}</strong></div>
          <div><span>更换时间</span><strong>{{ formatDateTime(replacementResult.request.replaced_at) }}</strong></div>
          <div><span>新 installation_id</span><strong>{{ replacementResult.data?.installation_id || '-' }}</strong></div>
          <div><span>失败无副作用</span><strong>{{ replacementResult.sideEffectFree === null ? '-' : (replacementResult.sideEffectFree ? '是' : '否，请复核') }}</strong></div>
        </div>
        <div v-if="!replacementResult.success && replacementResult.sideEffectFree !== null" class="operation-side-effect-proof"><strong>{{ replacementResult.sideEffectFree ? '事务回滚证据通过' : '失败后状态需要人工复核' }}</strong><span>{{ replacementResult.sideEffectFree ? '旧部件、新部件、目标位置和生命周期计数均未改变。' : '前后证据不一致，请检查数据库。' }}</span></div>
        <div v-if="replacementResult.success" class="alert alert-warning operation-reset-alert">旧安装记录已关闭，新安装记录已新增。demo 库状态已改变，如需恢复请执行完整 reset、schema、seed、verify。</div>
        <details><summary>查看提交前后状态与历史证据</summary><div class="evidence-grid"><div><strong>提交前</strong><pre>{{ toJson(replacementResult.before) }}</pre></div><div><strong>提交后</strong><pre>{{ toJson(replacementResult.after) }}</pre></div></div></details>
        <details v-if="replacementResult.details"><summary>查看后端错误详情</summary><pre>{{ toJson(replacementResult.details) }}</pre></details>
      </div>
    </section>

    <section class="card operation-section secondary-operation-section">
      <div class="card-header">
        <span>普通退役</span>
        <span class="muted">POST /api/v1/operations/retire</span>
      </div>

      <div class="operation-warning compact-operation-warning">
        <strong>拆卸不等于退役</strong>
        拆卸只关闭部件的安装区间；退役会写入 <code>retirement_record</code> 并把部件置为 <code>retired</code>，但不会删除历史数据。
        <code>installed</code> 部件必须先拆卸再退役；<code>under_maintenance</code> 部件应先完成维修，若不可修复则通过维修完成的 <code>irreparable</code> 事务退役。
      </div>

      <div class="operation-inline-presets">
        <span>快速填充，只填表：</span>
        <button
          v-for="scenario in retirementScenarios"
          :key="scenario.key"
          class="btn btn-outline btn-sm"
          type="button"
          :disabled="retirementSubmitting || !retirementScenarioAvailable(scenario)"
          @click="fillRetirementScenario(scenario)"
        >
          {{ scenario.buttonText }}
        </button>
      </div>
      <p v-if="!hasUnderMaintenanceRetirementCandidate" class="preview-disclaimer">
        当前没有 <code>under_maintenance</code> 部件；如需演示，请先在维修页面开始维修。
      </p>

      <div class="operation-form-layout">
        <form class="form-grid operation-request-form" @submit.prevent="submitRetirement">
          <div class="form-group form-span-2">
            <label for="retirement-candidate">退役部件候选</label>
            <select id="retirement-candidate" v-model="retirementCandidateSelection" :disabled="referenceLoading" @change="applyRetirementCandidate">
              <option value="">手工输入，或从真实部件台账选择</option>
              <option v-for="component in retirementCandidates" :key="component.component_no" :value="component.component_no">
                {{ retirementCandidateLabel(component) }}
              </option>
            </select>
            <span class="field-help">优先显示可普通退役对象，但仍保留 installed、under_maintenance 和 retired 部件用于数据库拦截演示。</span>
          </div>

          <div class="form-group form-span-2">
            <label for="retirement-component">部件编号 component_no</label>
            <input id="retirement-component" v-model.trim="retirementPayload.component_no" required placeholder="可自由输入部件编号" @input="handleRetirementComponentInput" @blur="refreshRetirementPreview" />
          </div>

          <div class="form-group">
            <label for="retirement-time">退役时间 retired_at</label>
            <input id="retirement-time" v-model="retirementPayload.retired_at" type="datetime-local" required />
          </div>

          <div class="form-group">
            <label for="retirement-operator">审批人 / 操作员 operator_no</label>
            <select id="retirement-operator" v-model="retirementPayload.operator_no" required>
              <option v-for="operator in operators" :key="operator.operator_no" :value="operator.operator_no">
                {{ operator.operator_no }}｜{{ operator.name }}｜{{ operator.role }}
              </option>
            </select>
          </div>

          <div class="form-group form-span-2">
            <label for="retirement-reason">退役原因 reason</label>
            <textarea id="retirement-reason" v-model.trim="retirementPayload.reason" rows="3" required></textarea>
          </div>

          <div v-if="retirementHasOpenOrder" class="form-group form-span-2">
            <label for="retirement-open-cancel-reason">待开始维修工单取消原因</label>
            <textarea id="retirement-open-cancel-reason" v-model.trim="retirementPayload.open_cancel_reason" rows="2" placeholder="请说明随本次退役一并取消待开始维修工单的原因"></textarea>
            <span class="field-help">当部件存在待开始维修工单并执行普通退役时必填；取消工单与退役由同一事务完成。</span>
          </div>

          <div class="form-group form-span-2">
            <label for="retirement-remark">备注 remark</label>
            <textarea id="retirement-remark" v-model.trim="retirementPayload.remark" rows="2"></textarea>
          </div>

          <div class="form-actions form-span-2">
            <button class="btn btn-primary" type="submit" :disabled="retirementSubmitting || retirementPreviewLoading">
              {{ retirementSubmitting ? '数据库事务处理中...' : '提交普通退役申请' }}
            </button>
            <span class="form-action-note">风险提示不会禁用提交；普通退役不会自动拆卸，最终结果由数据库事务裁决。</span>
          </div>
        </form>

        <aside class="operation-status-panel operation-preview-panel">
          <div class="operation-preview-heading"><h3>退役前状态预览</h3><span v-if="retirementPreviewLoading" class="muted">刷新中...</span></div>
          <div v-if="retirementPreviewError" class="inline-error">预览读取失败：{{ formatError(retirementPreviewError) }}</div>
          <template v-else>
            <div class="detail-row"><span class="detail-label">部件编号</span><span class="detail-value">{{ retirementComponentDetail?.component_no || '-' }}</span></div>
            <div class="detail-row"><span class="detail-label">部件型号</span><span class="detail-value">{{ retirementModelLabel }}</span></div>
            <div class="detail-row"><span class="detail-label">当前状态</span><span class="detail-value">{{ retirementComponentDetail?.current_status || '-' }}</span></div>
            <div class="detail-row"><span class="detail-label">当前飞机</span><span class="detail-value">{{ retirementComponentDetail?.current_aircraft_no || '-' }}</span></div>
            <div class="detail-row"><span class="detail-label">当前位置</span><span class="detail-value">{{ retirementComponentDetail?.current_position_code || '-' }}</span></div>
            <div class="detail-row"><span class="detail-label">已有退役记录</span><span class="detail-value">{{ retirementLifecycle?.retirement ? '是' : '否' }}</span></div>
            <div class="detail-row"><span class="detail-label">活动维修工单</span><span class="detail-value">{{ retirementActiveOrderSummary }}</span></div>
            <div class="detail-row"><span class="detail-label">退役时间</span><span class="detail-value">{{ formatDateTime(retirementPayload.retired_at) }}</span></div>
            <div class="detail-row"><span class="detail-label">退役原因</span><span class="detail-value">{{ retirementPayload.reason || '-' }}</span></div>
            <div class="detail-row"><span class="detail-label">审批人 / 操作员</span><span class="detail-value">{{ retirementSelectedOperator?.name || '-' }}</span></div>
          </template>
          <div :class="['operation-risk', `operation-risk-${retirementRisk.level}`]"><strong>{{ retirementRisk.title }}</strong><p>{{ retirementRisk.message }}</p></div>
          <p class="preview-disclaimer">以上为只读风险提示，不会阻止提交；最终结果以后端数据库事务为准。</p>
        </aside>
      </div>

      <div v-if="retirementResult" :class="['operation-result', retirementResultClass]">
        <div class="operation-result-title"><strong>{{ retirementResult.success ? '普通退役成功' : '数据库已拒绝本次退役' }}</strong><span>{{ retirementResult.success ? '数据库事务：已提交' : '数据库事务：未产生业务副作用' }}</span></div>
        <div class="operation-result-grid"><span>HTTP {{ retirementResult.status || '网络失败' }}</span><code>{{ retirementResult.error_code || 'SUCCESS' }}</code><span>{{ formatDateTime(retirementResult.occurred_at) }}</span></div>
        <p>{{ retirementResult.message }}</p>
        <div class="operation-result-summary">
          <div><span>部件编号</span><strong>{{ retirementResult.request.component_no }}</strong></div>
          <div><span>退役时间</span><strong>{{ formatDateTime(retirementResult.request.retired_at) }}</strong></div>
          <div><span>退役原因</span><strong>{{ retirementResult.request.reason }}</strong></div>
          <div><span>retirement_id</span><strong>{{ retirementResult.data?.retirement_id || '-' }}</strong></div>
          <div><span>提交前状态</span><strong>{{ retirementResult.before?.component?.current_status || '-' }}</strong></div>
          <div><span>提交后状态</span><strong>{{ retirementResult.after?.component?.current_status || '-' }}</strong></div>
          <div><span>RETIRED 事件数</span><strong>{{ retirementResult.before?.retired_event_count ?? '-' }} → {{ retirementResult.after?.retired_event_count ?? '-' }}</strong></div>
          <div><span>失败无副作用</span><strong>{{ retirementResult.sideEffectFree === null ? '-' : (retirementResult.sideEffectFree ? '是' : '否，请复核') }}</strong></div>
        </div>
        <div v-if="!retirementResult.success && retirementResult.sideEffectFree !== null" class="operation-side-effect-proof"><strong>{{ retirementResult.sideEffectFree ? '事务回滚证据通过' : '失败后状态需要人工复核' }}</strong><span>{{ retirementResult.sideEffectFree ? '部件状态、安装位置、退役记录、RETIRED 事件和活动维修工单均未改变。' : '前后证据不一致，请检查数据库。' }}</span></div>
        <div v-if="retirementResult.success" class="alert alert-warning operation-reset-alert">
          该部件已 retired，历史数据仍保留且生命周期可追溯。可在安装区域尝试再次安装，数据库应拒绝；如需恢复正式演示数据，请人工执行完整 demo reset、schema、seed、verify。
        </div>
        <details><summary>查看提交前后状态与退役证据</summary><div class="evidence-grid"><div><strong>提交前</strong><pre>{{ toJson(retirementResult.before) }}</pre></div><div><strong>提交后</strong><pre>{{ toJson(retirementResult.after) }}</pre></div></div></details>
        <details v-if="retirementResult.details"><summary>查看后端错误详情</summary><pre>{{ toJson(retirementResult.details) }}</pre></details>
      </div>
    </section>
  </div>
</template>

<script setup>
import { computed, onMounted, reactive, ref } from 'vue'
import { getAircraftAssembly, listAircraft } from '../api/modules/aircraft'
import { getComponent, getComponentLifecycle, listComponents } from '../api/modules/components'
import { listMaintenanceOrders } from '../api/modules/maintenance'
import { installComponent, removeComponent, replaceComponent, retireComponent } from '../api/modules/operations'
import { DEFAULT_AS_OF_TIME_LABEL } from '../api/config'
import { formatDateTime, formatError, formatStatus, statusClass } from '../utils/format'

const commonPositions = [
  'HYD-PUMP-L',
  'HYD-PUMP-R',
  'AVN-RACK-01',
  'LDG-NOSE-ACT',
  'WING-L-FLAP',
  'FUEL-METER-01',
  'FUEL-AUX-02',
]

// The backend currently has no operator-list endpoint. These active candidates mirror demo seed data.
const operators = [
  { operator_no: 'OP-DEMO-001', name: '张明远', role: '维修主管' },
  { operator_no: 'OP-DEMO-002', name: '李清航', role: '航线维修工程师' },
  { operator_no: 'OP-DEMO-003', name: '王若辰', role: '质量检查员' },
  { operator_no: 'OP-DEMO-004', name: '陈启航', role: '航材库房管理员' },
  { operator_no: 'OP-DEMO-005', name: '赵安宁', role: '适航审核员' },
  { operator_no: 'OP-DEMO-006', name: '周景行', role: '维修数据审计员' },
]

const scenarios = [
  {
    key: 'legal', code: '1', title: '合法安装空闲部件', buttonText: '填充合法安装样例',
    description: '空闲液压泵安装至 DEMO-AC-02 的右侧液压泵位。',
    payload: {
      component_no: 'DEMO-C-HYD-002', aircraft_no: 'DEMO-AC-02', position_code: 'HYD-PUMP-R',
      installed_at: '2026-07-25T09:00', operator_no: 'OP-DEMO-002',
      install_reason: '演示合法安装：质量放行后的液压泵组件安装至 DEMO-AC-02 右侧液压泵位。',
    },
  },
  {
    key: 'duplicate', code: '2', title: '重复安装已装机部件', buttonText: '填充重复安装样例',
    description: '尝试把已在役部件再次安装至另一架飞机。',
    payload: {
      component_no: 'DEMO-C-HYD-001', aircraft_no: 'DEMO-AC-02', position_code: 'HYD-PUMP-R',
      installed_at: '2026-07-25T09:30', operator_no: 'OP-DEMO-002',
      install_reason: '演示非法操作：尝试重复安装已在役部件。',
    },
  },
  {
    key: 'occupied', code: '3', title: '安装到已占用位置', buttonText: '填充位置占用样例',
    description: '尝试把可用部件安装到已有部件占用的位置。',
    payload: {
      component_no: 'DEMO-C-CTRL-002', aircraft_no: 'DEMO-AC-01', position_code: 'HYD-PUMP-L',
      installed_at: '2026-07-25T09:40', operator_no: 'OP-DEMO-002',
      install_reason: '演示非法操作：尝试安装到已占用位置。',
    },
  },
  {
    key: 'retired', code: '4', title: '安装已退役部件', buttonText: '填充退役部件样例',
    description: '尝试让终态部件重新进入安装流程。',
    payload: {
      component_no: 'DEMO-C-FUEL-001', aircraft_no: 'DEMO-AC-02', position_code: 'FUEL-AUX-02',
      installed_at: '2026-07-25T09:50', operator_no: 'OP-DEMO-002',
      install_reason: '演示非法操作：尝试安装已退役燃油调节阀。',
    },
  },
]

const removeScenarios = [
  {
    key: 'legal-remove', buttonText: '填充合法拆卸样例',
    payload: {
      component_no: 'DEMO-C-FUEL-002', removed_at: '2026-07-26T10:00',
      remove_reason: '演示拆卸：燃油调节阀例行检查发现响应延迟，拆卸后进入维修建单流程。',
      operator_no: 'OP-DEMO-002', next_status: 'maintenance_pending',
    },
  },
  {
    key: 'retired-remove', buttonText: '填充非法拆卸：退役部件',
    payload: {
      component_no: 'DEMO-C-FUEL-001', removed_at: '2026-07-26T10:10',
      remove_reason: '非法演示：尝试拆卸已退役部件。',
      operator_no: 'OP-DEMO-002', next_status: 'maintenance_pending',
    },
  },
  {
    key: 'available-remove', buttonText: '填充非法拆卸：未安装部件',
    payload: {
      component_no: 'DEMO-C-HYD-002', removed_at: '2026-07-26T10:20',
      remove_reason: '非法演示：尝试拆卸未安装部件。',
      operator_no: 'OP-DEMO-002', next_status: 'maintenance_pending',
    },
  },
]

const replacementScenarios = [
  {
    key: 'legal-replacement', buttonText: '填充合法更换样例',
    payload: {
      old_component_no: 'DEMO-C-CTRL-001', new_component_no: 'DEMO-C-CTRL-002',
      replaced_at: '2026-07-27T09:00',
      remove_reason: '演示更换：襟翼控制面组件达到计划检查节点，拆下进入检测流程。',
      removed_by: 'OP-DEMO-002', old_next_status: 'maintenance_pending',
      new_install_reason: '演示更换：安装同型号可用备件，恢复飞机当前位置配置。',
      new_installed_by: 'OP-DEMO-002',
    },
  },
  {
    key: 'different-model', buttonText: '填充非法更换样例：新旧型号不一致',
    payload: {
      old_component_no: 'DEMO-C-CTRL-001', new_component_no: 'DEMO-C-HYD-002',
      replaced_at: '2026-07-27T09:10', remove_reason: '非法演示：尝试使用不同型号部件执行普通更换。',
      removed_by: 'OP-DEMO-002', old_next_status: 'maintenance_pending',
      new_install_reason: '非法演示：不同型号部件不得作为普通更换备件。', new_installed_by: 'OP-DEMO-002',
    },
  },
  {
    key: 'installed-new', buttonText: '填充非法更换样例：新部件已安装',
    payload: {
      old_component_no: 'DEMO-C-CTRL-001', new_component_no: 'DEMO-C-HYD-001',
      replaced_at: '2026-07-27T09:20', remove_reason: '非法演示：尝试更换旧部件。',
      removed_by: 'OP-DEMO-002', old_next_status: 'maintenance_pending',
      new_install_reason: '非法演示：尝试使用已安装部件作为新部件。', new_installed_by: 'OP-DEMO-002',
    },
  },
  {
    key: 'retired-new', buttonText: '填充非法更换样例：新部件已退役',
    payload: {
      old_component_no: 'DEMO-C-CTRL-001', new_component_no: 'DEMO-C-FUEL-001',
      replaced_at: '2026-07-27T09:30', remove_reason: '非法演示：尝试更换旧部件。',
      removed_by: 'OP-DEMO-002', old_next_status: 'maintenance_pending',
      new_install_reason: '非法演示：尝试使用已退役部件作为新部件。', new_installed_by: 'OP-DEMO-002',
    },
  },
  {
    key: 'uninstalled-old', buttonText: '填充非法更换样例：旧部件未安装',
    payload: {
      old_component_no: 'DEMO-C-HYD-002', new_component_no: 'DEMO-C-CTRL-002',
      replaced_at: '2026-07-27T09:40', remove_reason: '非法演示：旧部件当前未安装，无法执行更换。',
      removed_by: 'OP-DEMO-002', old_next_status: 'maintenance_pending',
      new_install_reason: '非法演示：尝试在不存在的安装区间上执行更换。', new_installed_by: 'OP-DEMO-002',
    },
  },
]

const retirementScenarios = [
  {
    key: 'legal-retirement', buttonText: '填充合法普通退役样例', preferredStatus: ['available', 'maintenance_pending'],
    payload: {
      component_no: 'DEMO-C-HYD-002', retired_at: '2026-07-28T09:00',
      reason: '演示普通退役：该备件达到寿命评估上限，按航材管理要求执行主动退役。',
      operator_no: 'OP-DEMO-005', open_cancel_reason: '', remark: '阶段 8.3.6 普通退役事务演示。',
    },
  },
  {
    key: 'installed-retirement', buttonText: '填充非法退役样例：已安装部件', requiredStatus: 'installed',
    payload: {
      component_no: 'DEMO-C-HYD-001', retired_at: '2026-07-28T09:10',
      reason: '非法演示：尝试直接退役仍安装在飞机上的部件。',
      operator_no: 'OP-DEMO-005', open_cancel_reason: '', remark: '退役前必须先拆卸；普通退役不得自动关闭安装记录。',
    },
  },
  {
    key: 'repeated-retirement', buttonText: '填充非法退役样例：重复退役', requiredStatus: 'retired',
    payload: {
      component_no: 'DEMO-C-FUEL-001', retired_at: '2026-07-28T09:20',
      reason: '非法演示：尝试重复退役已 retired 部件。',
      operator_no: 'OP-DEMO-005', open_cancel_reason: '', remark: '已退役部件不应再次产生普通退役记录。',
    },
  },
  {
    key: 'maintenance-retirement', buttonText: '填充非法退役样例：维修中部件', requiredStatus: 'under_maintenance',
    payload: {
      component_no: 'DEMO-C-AVN-002', retired_at: '2026-07-28T09:30',
      reason: '非法演示：尝试通过普通退役结束维修中部件生命周期。',
      operator_no: 'OP-DEMO-005', open_cancel_reason: '', remark: '维修中部件应先完成维修；不可修复时走 irreparable 退役事务。',
    },
  },
]

const payload = reactive({ ...scenarios[0].payload })
const components = ref([])
const aircraft = ref([])
const selectedComponent = ref(null)
const assemblyData = ref(null)
const positionSelection = ref(payload.position_code)
const selectedScenarioKey = ref('legal')
const referenceLoading = ref(true)
const referenceError = ref(null)
const previewLoading = ref(false)
const previewError = ref(null)
const submitLoading = ref(false)
const result = ref(null)
let previewRequestId = 0

const removePayload = reactive({ ...removeScenarios[0].payload })
const removeCandidates = ref([])
const removeCandidateSelection = ref(removePayload.component_no)
const removeAircraftSelection = ref('')
const removeComponentDetail = ref(null)
const removeAssembly = ref(null)
const removeCandidatesLoading = ref(false)
const removePreviewLoading = ref(false)
const removePreviewError = ref(null)
const removeSubmitting = ref(false)
const removeResult = ref(null)
let removePreviewRequestId = 0
const replacementPayload = reactive({ ...replacementScenarios[0].payload })
const replacementAircraftSelection = ref('')
const replacementOldSelection = ref(replacementPayload.old_component_no)
const replacementNewSelection = ref(replacementPayload.new_component_no)
const replacementAvailableCandidates = ref([])
const replacementOldDetail = ref(null)
const replacementNewDetail = ref(null)
const replacementAssembly = ref(null)
const replacementCandidatesLoading = ref(false)
const replacementPreviewLoading = ref(false)
const replacementPreviewError = ref(null)
const replacementSubmitting = ref(false)
const replacementResult = ref(null)
let replacementPreviewRequestId = 0
const retirementPayload = reactive({ ...retirementScenarios[0].payload })
const retirementCandidateSelection = ref(retirementPayload.component_no)
const retirementComponentDetail = ref(null)
const retirementLifecycle = ref(null)
const retirementMaintenanceOrders = ref([])
const retirementPreviewLoading = ref(false)
const retirementPreviewError = ref(null)
const retirementSubmitting = ref(false)
const retirementResult = ref(null)
let retirementPreviewRequestId = 0

const selectedAircraft = computed(() => assemblyData.value?.aircraft
  || aircraft.value.find((item) => item.aircraft_no === payload.aircraft_no)
  || null)
const assemblyRows = computed(() => assemblyData.value?.assembly || [])
const selectedOperator = computed(() => operators.find((item) => item.operator_no === payload.operator_no) || null)
const targetOccupant = computed(() => assemblyRows.value.find((item) => item.position_code === payload.position_code) || null)
const positionOptions = computed(() => {
  const options = new Map(commonPositions.map((code) => [code, { code, occupant: null, source: '常用位置' }]))
  assemblyRows.value.forEach((row) => {
    options.set(row.position_code, { code: row.position_code, occupant: row.component_no, source: '当前装配' })
  })
  return [...options.values()]
})

const riskAssessment = computed(() => {
  if (previewLoading.value) return { level: 'neutral', title: '正在计算风险', message: '正在读取数据库中的当前状态。' }
  if (!selectedComponent.value || !selectedAircraft.value || !payload.position_code) {
    return { level: 'neutral', title: '信息尚未完整', message: '请选择部件、飞机和安装位置后查看预计风险。' }
  }
  const risks = []
  if (selectedComponent.value.current_status !== 'available') {
    risks.push(`当前部件为 ${selectedComponent.value.current_status}，数据库预计会拒绝非 available 部件的安装`)
  }
  if (selectedAircraft.value.service_status === 'retired') {
    risks.push('目标飞机已 retired，数据库预计会拒绝安装')
  }
  if (targetOccupant.value) {
    risks.push(`目标位置 ${payload.position_code} 当前由 ${targetOccupant.value.component_no} 占用，数据库预计会拒绝覆盖安装`)
  }
  if (risks.length) return { level: 'danger', title: '预计存在数据库冲突', message: `${risks.join('；')}。` }
  return {
    level: 'success',
    title: '当前未发现明显冲突',
    message: `部件为 available，目标位置 ${payload.position_code} 未占用，本次申请预计可以提交。`,
  }
})

const removeOperator = computed(() => operators.find((item) => item.operator_no === removePayload.operator_no) || null)
const removeAircraftOptions = computed(() => {
  const grouped = new Map()
  removeCandidates.value.forEach((component) => {
    if (!component.current_aircraft_no) return
    const existing = grouped.get(component.current_aircraft_no)
    if (existing) {
      existing.installed_count += 1
      return
    }
    const aircraftDetail = aircraft.value.find((item) => item.aircraft_no === component.current_aircraft_no)
    grouped.set(component.current_aircraft_no, {
      aircraft_no: component.current_aircraft_no,
      aircraft_model: aircraftDetail?.aircraft_model || null,
      installed_count: 1,
    })
  })
  return [...grouped.values()].sort((left, right) => left.aircraft_no.localeCompare(right.aircraft_no))
})
const filteredRemoveCandidates = computed(() => removeAircraftSelection.value
  ? removeCandidates.value.filter((component) => component.current_aircraft_no === removeAircraftSelection.value)
  : removeCandidates.value)
const removeActiveInstallation = computed(() => (removeAssembly.value?.assembly || [])
  .find((row) => row.component_no === removePayload.component_no) || null)
const removeRisk = computed(() => {
  if (removePreviewLoading.value) return { level: 'neutral', title: '正在读取活动安装', message: '请稍候。' }
  if (!removeComponentDetail.value) return { level: 'neutral', title: '尚未读取部件', message: '请选择或输入部件编号。' }
  const risks = []
  if (removeComponentDetail.value.current_status !== 'installed') risks.push(`部件当前为 ${removeComponentDetail.value.current_status}，不是 installed`)
  if (!removeActiveInstallation.value) risks.push('没有可关闭的活动安装记录')
  if (risks.length) return { level: 'danger', title: '预计拆卸会被拒绝', message: `${risks.join('；')}。` }
  return { level: 'success', title: '当前具备拆卸前提', message: `活动安装位于 ${removeComponentDetail.value.current_aircraft_no} / ${removeComponentDetail.value.current_position_code}，可提交数据库事务。` }
})
const removeResultClass = computed(() => {
  if (removeResult.value?.success) return 'operation-result-success'
  if (removeResult.value?.status === 409) return 'operation-result-conflict'
  return 'operation-result-error'
})
const filteredReplacementOldCandidates = computed(() => replacementAircraftSelection.value
  ? removeCandidates.value.filter((component) => component.current_aircraft_no === replacementAircraftSelection.value)
  : removeCandidates.value)
const sortedReplacementNewCandidates = computed(() => [...replacementAvailableCandidates.value].sort((left, right) => {
  const leftScore = compareComponentModels(replacementOldDetail.value, left)?.matches ? 0 : 1
  const rightScore = compareComponentModels(replacementOldDetail.value, right)?.matches ? 0 : 1
  return leftScore - rightScore || left.component_no.localeCompare(right.component_no)
}))
const replacementOldInstallation = computed(() => (replacementAssembly.value?.assembly || [])
  .find((row) => row.component_no === replacementPayload.old_component_no) || null)
const replacementRisk = computed(() => {
  if (replacementPreviewLoading.value) return { level: 'neutral', title: '正在读取更换前提', message: '请稍候。' }
  const risks = []
  if (!replacementOldDetail.value) risks.push('未读取到旧部件')
  else if (replacementOldDetail.value.current_status !== 'installed') risks.push(`旧部件当前为 ${replacementOldDetail.value.current_status}，不是 installed`)
  if (replacementOldDetail.value && !replacementOldInstallation.value) risks.push('旧部件没有可关闭的活动安装记录')
  if (!replacementNewDetail.value) risks.push('未读取到新部件')
  else if (replacementNewDetail.value.current_status !== 'available') risks.push(`新部件当前为 ${replacementNewDetail.value.current_status}，不是 available`)
  const modelComparison = compareComponentModels(replacementOldDetail.value, replacementNewDetail.value)
  if (modelComparison && !modelComparison.matches) risks.push('新旧部件型号不一致。数据库将拒绝普通更换事务')
  if (replacementPayload.old_component_no === replacementPayload.new_component_no) risks.push('新旧部件编号相同')
  if (risks.length) return { level: 'danger', title: '预计更换会被拒绝', message: `${risks.join('；')}。` }
  return {
    level: 'success', title: '当前具备更换前提',
    message: `旧安装将于 ${formatDateTime(replacementPayload.replaced_at)} 关闭，新部件将安装至 ${replacementOldDetail.value.current_aircraft_no} / ${replacementOldDetail.value.current_position_code}。`,
  }
})
const replacementResultClass = computed(() => {
  if (replacementResult.value?.success) return 'operation-result-success'
  if (replacementResult.value?.status === 409) return 'operation-result-conflict'
  return 'operation-result-error'
})
const retirementCandidates = computed(() => {
  const priority = { available: 0, maintenance_pending: 1, installed: 2, under_maintenance: 3, retired: 4 }
  return [...components.value].sort((left, right) => {
    const leftRank = priority[left.current_status] ?? 9
    const rightRank = priority[right.current_status] ?? 9
    return leftRank - rightRank || left.component_no.localeCompare(right.component_no)
  })
})
const hasUnderMaintenanceRetirementCandidate = computed(() => components.value.some(
  (component) => component.current_status === 'under_maintenance',
))
const retirementActiveOrders = computed(() => retirementMaintenanceOrders.value.filter(
  (order) => ['open', 'in_progress'].includes(order.status),
))
const retirementHasOpenOrder = computed(() => retirementActiveOrders.value.some(
  (order) => order.status === 'open',
))
const retirementSelectedOperator = computed(() => operators.find(
  (operator) => operator.operator_no === retirementPayload.operator_no,
) || null)
const retirementModelLabel = computed(() => {
  if (!retirementComponentDetail.value) return '-'
  return `${retirementComponentDetail.value.model_code || '-'}｜${retirementComponentDetail.value.model_name || '-'}`
})
const retirementActiveOrderSummary = computed(() => {
  if (!retirementActiveOrders.value.length) return '无'
  return retirementActiveOrders.value.map((order) => `#${order.maintenance_id} ${order.status}`).join('；')
})
const retirementRisk = computed(() => {
  if (retirementPreviewLoading.value) return { level: 'neutral', title: '正在读取退役前提', message: '请稍候。' }
  const component = retirementComponentDetail.value
  if (!component) return { level: 'neutral', title: '尚未读取部件', message: '请选择或输入部件编号。' }
  if (component.current_status === 'installed') {
    return { level: 'danger', title: '数据库预计拒绝普通退役', message: '该部件当前仍安装在飞机上，普通退役不能替代拆卸。请先执行拆卸，再退役。' }
  }
  if (component.current_status === 'under_maintenance') {
    return { level: 'danger', title: '数据库预计拒绝普通退役', message: '该部件正在维修中，普通退役不处理维修中的部件。若不可修复，请在维修完成时选择 irreparable。' }
  }
  if (component.current_status === 'retired' || retirementLifecycle.value?.retirement) {
    return { level: 'danger', title: '数据库预计拒绝重复退役', message: '该部件已存在退役记录，不得再次产生普通退役记录。' }
  }
  const inProgressOrder = retirementActiveOrders.value.find((order) => order.status === 'in_progress')
  if (inProgressOrder) {
    return { level: 'danger', title: '数据库预计拒绝普通退役', message: `维修工单 #${inProgressOrder.maintenance_id} 正在处理中，应完成维修；不可修复时走 irreparable 退役事务。` }
  }
  const openOrder = retirementActiveOrders.value.find((order) => order.status === 'open')
  if (openOrder && !retirementPayload.open_cancel_reason.trim()) {
    return { level: 'danger', title: '需要填写 open 工单取消原因', message: `部件存在 open 工单 #${openOrder.maintenance_id}。普通退役事务必须在同一事务内取消该工单并记录原因。` }
  }
  if (!['available', 'maintenance_pending'].includes(component.current_status)) {
    return { level: 'danger', title: '数据库预计拒绝普通退役', message: `当前状态为 ${component.current_status}，普通退役只接受 available 或 maintenance_pending。` }
  }
  return {
    level: 'success', title: '当前具备普通退役前提',
    message: openOrder
      ? `部件为 ${component.current_status}；提交时将同事务取消 open 工单并写入退役记录。`
      : `部件为 ${component.current_status} 且无活动维修工单，预计可以提交普通退役事务。`,
  }
})
const retirementResultClass = computed(() => {
  if (retirementResult.value?.success) return 'operation-result-success'
  if (retirementResult.value?.status === 409) return 'operation-result-conflict'
  return 'operation-result-error'
})

onMounted(async () => {
  await Promise.all([loadReferenceData(), loadRemoveCandidates(), loadReplacementAvailableCandidates()])
  initializeReplacementSelections()
  initializeRetirementSelection()
  await Promise.all([refreshRemovePreview(), refreshReplacementPreview(), refreshRetirementPreview()])
})

async function loadReferenceData() {
  referenceLoading.value = true
  referenceError.value = null
  try {
    const [componentResult, aircraftResult] = await Promise.all([
      listComponents({ page: 1, page_size: 100 }),
      listAircraft({ page: 1, page_size: 100 }),
    ])
    components.value = componentResult.data || []
    aircraft.value = aircraftResult.data || []
    await refreshPreview()
  } catch (error) {
    referenceError.value = error
  } finally {
    referenceLoading.value = false
  }
}

async function refreshPreview() {
  const requestId = ++previewRequestId
  previewLoading.value = true
  previewError.value = null
  try {
    const [componentResult, assemblyResult] = await Promise.all([
      payload.component_no ? getComponent(payload.component_no) : Promise.resolve({ data: null }),
      payload.aircraft_no ? getAircraftAssembly(payload.aircraft_no) : Promise.resolve({ data: null }),
    ])
    if (requestId !== previewRequestId) return
    selectedComponent.value = componentResult.data
    assemblyData.value = assemblyResult.data
    const index = components.value.findIndex((item) => item.component_no === selectedComponent.value?.component_no)
    if (index >= 0) components.value[index] = { ...components.value[index], ...selectedComponent.value }
    syncPositionSelection()
  } catch (error) {
    if (requestId === previewRequestId) previewError.value = error
  } finally {
    if (requestId === previewRequestId) previewLoading.value = false
  }
}

function handleComponentChange() {
  selectedScenarioKey.value = ''
  result.value = null
  refreshPreview()
}

function handleAircraftChange() {
  selectedScenarioKey.value = ''
  result.value = null
  refreshPreview()
}

function applyPositionSelection() {
  if (positionSelection.value !== '__custom__') payload.position_code = positionSelection.value
  else if (positionOptions.value.some((item) => item.code === payload.position_code)) payload.position_code = ''
  selectedScenarioKey.value = ''
  result.value = null
}

function syncPositionSelection() {
  positionSelection.value = positionOptions.value.some((item) => item.code === payload.position_code)
    ? payload.position_code
    : '__custom__'
  selectedScenarioKey.value = ''
}

async function fillScenario(scenario) {
  Object.assign(payload, scenario.payload)
  selectedScenarioKey.value = scenario.key
  positionSelection.value = scenario.payload.position_code
  result.value = null
  await refreshPreview()
  selectedScenarioKey.value = scenario.key
}

async function submitInstall() {
  submitLoading.value = true
  try {
    result.value = null
    const request = { ...payload }
    const before = captureEvidence()
    let outcome
    try {
      const response = await installComponent(request)
      outcome = {
        success: true,
        status: 200,
        error_code: null,
        message: response.message || '安装事务执行成功',
        data: response.data,
        details: null,
      }
    } catch (error) {
      outcome = {
        success: false,
        status: error.status || 0,
        error_code: error.error_code || error.code || 'REQUEST_FAILED',
        message: error.message || '安装申请被拒绝',
        data: null,
        details: error.details || error.detail || null,
      }
    }

    await refreshPreview()
    const after = captureEvidence()
    result.value = {
      ...outcome,
      request,
      before,
      after,
      occurred_at: new Date().toISOString(),
      businessConflict: outcome.status === 409 && outcome.error_code === 'DATABASE_BUSINESS_CONFLICT',
      sideEffectFree: outcome.success ? null : evidenceEqual(before, after),
    }
  } finally {
    submitLoading.value = false
  }
}

function captureEvidence() {
  return {
    component: selectedComponent.value ? {
      component_no: selectedComponent.value.component_no,
      current_status: selectedComponent.value.current_status,
      current_aircraft_no: selectedComponent.value.current_aircraft_no || null,
      current_position_code: selectedComponent.value.current_position_code || null,
    } : null,
    target_position: targetOccupant.value ? {
      position_code: targetOccupant.value.position_code,
      component_no: targetOccupant.value.component_no,
    } : null,
  }
}

function evidenceEqual(before, after) {
  return JSON.stringify(before) === JSON.stringify(after)
}

function componentOptionLabel(component) {
  const location = component.current_aircraft_no
    ? `${component.current_aircraft_no} / ${component.current_position_code || '-'}`
    : component.current_status === 'installed' ? '位置请选中后查看'
      : component.current_status === 'retired' ? '已退役' : '未安装'
  return `${component.component_no}｜${component.model_name}｜${component.current_status}｜${location}`
}

function aircraftOptionLabel(item) {
  return `${item.aircraft_no}｜${item.aircraft_model}｜${item.service_status}`
}

function positionOptionLabel(position) {
  return position.occupant
    ? `${position.code}｜当前被 ${position.occupant} 占用`
    : `${position.code}｜${position.source}`
}

function resultClass(value) {
  if (value.success) return 'operation-result-success'
  if (value.businessConflict) return 'operation-result-conflict'
  return 'operation-result-error'
}

async function loadRemoveCandidates() {
  removeCandidatesLoading.value = true
  try {
    const response = await listComponents({ page: 1, page_size: 100, current_status: 'installed' })
    removeCandidates.value = await Promise.all((response.data || []).map(async (component) => {
      try {
        const detailResponse = await getComponent(component.component_no)
        return { ...component, ...detailResponse.data }
      } catch {
        return component
      }
    }))
    const selectedComponentForRemoval = removeCandidates.value.find(
      (component) => component.component_no === removePayload.component_no,
    )
    if (selectedComponentForRemoval?.current_aircraft_no) {
      removeAircraftSelection.value = selectedComponentForRemoval.current_aircraft_no
      removeCandidateSelection.value = selectedComponentForRemoval.component_no
    }
  } catch (error) {
    removePreviewError.value = error
  } finally {
    removeCandidatesLoading.value = false
  }
}

async function refreshRemovePreview() {
  const requestId = ++removePreviewRequestId
  removePreviewError.value = null
  removeComponentDetail.value = null
  removeAssembly.value = null
  if (!removePayload.component_no.trim()) return

  removePreviewLoading.value = true
  try {
    const componentResponse = await getComponent(removePayload.component_no.trim())
    const component = componentResponse.data
    let assembly = null
    if (component?.current_aircraft_no) {
      const assemblyResponse = await getAircraftAssembly(component.current_aircraft_no)
      assembly = assemblyResponse.data
    }
    if (requestId !== removePreviewRequestId) return
    removeComponentDetail.value = component
    removeAssembly.value = assembly
  } catch (error) {
    if (requestId === removePreviewRequestId) removePreviewError.value = error
  } finally {
    if (requestId === removePreviewRequestId) removePreviewLoading.value = false
  }
}

function applyRemoveCandidate() {
  if (!removeCandidateSelection.value) return
  const selected = removeCandidates.value.find(
    (component) => component.component_no === removeCandidateSelection.value,
  )
  removePayload.component_no = removeCandidateSelection.value
  if (selected?.current_aircraft_no) removeAircraftSelection.value = selected.current_aircraft_no
  removeResult.value = null
  refreshRemovePreview()
}

function handleRemoveAircraftChange() {
  const current = removeCandidates.value.find(
    (component) => component.component_no === removePayload.component_no.trim(),
  )
  if (!removeAircraftSelection.value || current?.current_aircraft_no === removeAircraftSelection.value) {
    removeCandidateSelection.value = current?.component_no || ''
    return
  }
  removeCandidateSelection.value = ''
  removePayload.component_no = ''
  removeComponentDetail.value = null
  removeAssembly.value = null
  removePreviewError.value = null
  removeResult.value = null
}

function handleRemoveComponentInput() {
  const matched = removeCandidates.value.find((item) => item.component_no === removePayload.component_no.trim())
  removeCandidateSelection.value = matched?.component_no || ''
  if (matched?.current_aircraft_no) removeAircraftSelection.value = matched.current_aircraft_no
  removeResult.value = null
}

async function fillRemoveScenario(scenario) {
  Object.assign(removePayload, scenario.payload)
  removeCandidateSelection.value = removeCandidates.value.some(
    (item) => item.component_no === scenario.payload.component_no,
  ) ? scenario.payload.component_no : ''
  const matched = removeCandidates.value.find(
    (item) => item.component_no === scenario.payload.component_no,
  )
  removeAircraftSelection.value = matched?.current_aircraft_no || ''
  removeResult.value = null
  await refreshRemovePreview()
}

async function fetchRemoveEvidence(componentNo, locationHint = null) {
  try {
    const componentResponse = await getComponent(componentNo)
    const component = componentResponse.data
    const observedAircraftNo = component.current_aircraft_no || locationHint?.observed_aircraft_no || null
    const observedPositionCode = component.current_position_code || locationHint?.observed_position_code || null
    let assemblyRowsForEvidence = []
    if (observedAircraftNo) {
      const assemblyResponse = await getAircraftAssembly(observedAircraftNo)
      assemblyRowsForEvidence = assemblyResponse.data?.assembly || []
    }
    const activeInstallation = assemblyRowsForEvidence.find((row) => row.component_no === componentNo) || null
    const originalPositionOccupant = observedPositionCode
      ? assemblyRowsForEvidence.find((row) => row.position_code === observedPositionCode) || null
      : null
    return {
      component_no: component.component_no,
      current_status: component.current_status,
      current_aircraft_no: component.current_aircraft_no || null,
      current_position_code: component.current_position_code || null,
      active_installation: activeInstallation ? {
        aircraft_no: observedAircraftNo,
        position_code: activeInstallation.position_code,
        installed_at: activeInstallation.installed_at,
      } : null,
      observed_aircraft_no: observedAircraftNo,
      observed_position_code: observedPositionCode,
      original_position_occupant: originalPositionOccupant?.component_no || null,
    }
  } catch (error) {
    return {
      component_no: componentNo,
      evidence_error: formatError(error),
    }
  }
}

function removeEvidenceEqual(before, after) {
  const comparable = (value) => ({
    current_status: value?.current_status || null,
    current_aircraft_no: value?.current_aircraft_no || null,
    current_position_code: value?.current_position_code || null,
    original_position_occupant: value?.original_position_occupant || null,
  })
  return JSON.stringify(comparable(before)) === JSON.stringify(comparable(after))
}

async function submitRemove() {
  removeSubmitting.value = true
  try {
    removeResult.value = null
    const request = { ...removePayload, component_no: removePayload.component_no.trim() }
    const before = await fetchRemoveEvidence(request.component_no)
    let outcome
    try {
      const response = await removeComponent(request)
      outcome = {
        success: true,
        status: 200,
        error_code: null,
        message: response.message || '拆卸事务执行成功',
        data: response.data,
        details: null,
      }
    } catch (error) {
      outcome = {
        success: false,
        status: error.status || 0,
        error_code: error.error_code || error.code || 'REQUEST_FAILED',
        message: error.message || '拆卸请求被拒绝',
        data: null,
        details: error.details || error.detail || null,
      }
    }

    const after = await fetchRemoveEvidence(request.component_no, before)
    removeResult.value = {
      ...outcome,
      request,
      before,
      after,
      occurred_at: new Date().toISOString(),
      sideEffectFree: outcome.success ? null : removeEvidenceEqual(before, after),
    }
    await Promise.all([loadRemoveCandidates(), refreshRemovePreview()])
  } finally {
    removeSubmitting.value = false
  }
}

function removeCandidateLabel(component) {
  const location = component.current_aircraft_no
    ? `${component.current_aircraft_no} / ${component.current_position_code || '-'}`
    : '未读取到当前安装位置'
  return `${component.component_no}｜${location}｜${component.model_name || component.model_no || '-'}｜${component.current_status}`
}

async function loadReplacementAvailableCandidates() {
  replacementCandidatesLoading.value = true
  try {
    const response = await listComponents({ page: 1, page_size: 100, current_status: 'available' })
    replacementAvailableCandidates.value = await Promise.all((response.data || []).map(async (component) => {
      try {
        const detailResponse = await getComponent(component.component_no)
        return { ...component, ...detailResponse.data }
      } catch {
        return component
      }
    }))
  } catch (error) {
    replacementPreviewError.value = error
  } finally {
    replacementCandidatesLoading.value = false
  }
}

function initializeReplacementSelections() {
  const oldComponent = removeCandidates.value.find(
    (component) => component.component_no === replacementPayload.old_component_no,
  )
  const newComponent = replacementAvailableCandidates.value.find(
    (component) => component.component_no === replacementPayload.new_component_no,
  )
  replacementOldSelection.value = oldComponent?.component_no || ''
  replacementNewSelection.value = newComponent?.component_no || ''
  replacementAircraftSelection.value = oldComponent?.current_aircraft_no || ''
}

async function refreshReplacementPreview() {
  const requestId = ++replacementPreviewRequestId
  replacementPreviewError.value = null
  replacementOldDetail.value = null
  replacementNewDetail.value = null
  replacementAssembly.value = null
  const oldComponentNo = replacementPayload.old_component_no.trim()
  const newComponentNo = replacementPayload.new_component_no.trim()
  if (!oldComponentNo && !newComponentNo) return

  replacementPreviewLoading.value = true
  try {
    const [oldResponse, newResponse] = await Promise.all([
      oldComponentNo ? getComponent(oldComponentNo) : Promise.resolve({ data: null }),
      newComponentNo ? getComponent(newComponentNo) : Promise.resolve({ data: null }),
    ])
    let assembly = null
    if (oldResponse.data?.current_aircraft_no) {
      const assemblyResponse = await getAircraftAssembly(oldResponse.data.current_aircraft_no)
      assembly = assemblyResponse.data
    }
    if (requestId !== replacementPreviewRequestId) return
    replacementOldDetail.value = oldResponse.data
    replacementNewDetail.value = newResponse.data
    replacementAssembly.value = assembly
  } catch (error) {
    if (requestId === replacementPreviewRequestId) replacementPreviewError.value = error
  } finally {
    if (requestId === replacementPreviewRequestId) replacementPreviewLoading.value = false
  }
}

function handleReplacementAircraftChange() {
  const current = removeCandidates.value.find(
    (component) => component.component_no === replacementPayload.old_component_no.trim(),
  )
  if (!replacementAircraftSelection.value || current?.current_aircraft_no === replacementAircraftSelection.value) {
    replacementOldSelection.value = current?.component_no || ''
    return
  }
  replacementOldSelection.value = ''
  replacementPayload.old_component_no = ''
  replacementOldDetail.value = null
  replacementAssembly.value = null
  replacementResult.value = null
}

async function applyReplacementOldCandidate() {
  const selected = removeCandidates.value.find(
    (component) => component.component_no === replacementOldSelection.value,
  )
  if (!selected) return
  replacementPayload.old_component_no = selected.component_no
  replacementAircraftSelection.value = selected.current_aircraft_no || ''
  replacementResult.value = null
  await refreshReplacementPreview()
}

async function applyReplacementNewCandidate() {
  if (!replacementNewSelection.value) return
  replacementPayload.new_component_no = replacementNewSelection.value
  replacementResult.value = null
  await refreshReplacementPreview()
}

function handleReplacementOldInput() {
  const matched = removeCandidates.value.find(
    (component) => component.component_no === replacementPayload.old_component_no.trim(),
  )
  replacementOldSelection.value = matched?.component_no || ''
  if (matched?.current_aircraft_no) replacementAircraftSelection.value = matched.current_aircraft_no
  replacementResult.value = null
}

function handleReplacementNewInput() {
  const matched = replacementAvailableCandidates.value.find(
    (component) => component.component_no === replacementPayload.new_component_no.trim(),
  )
  replacementNewSelection.value = matched?.component_no || ''
  replacementResult.value = null
}

async function fillReplacementScenario(scenario) {
  Object.assign(replacementPayload, scenario.payload)
  const oldComponent = removeCandidates.value.find(
    (component) => component.component_no === scenario.payload.old_component_no,
  )
  const newComponent = replacementAvailableCandidates.value.find(
    (component) => component.component_no === scenario.payload.new_component_no,
  )
  replacementOldSelection.value = oldComponent?.component_no || ''
  replacementNewSelection.value = newComponent?.component_no || ''
  replacementAircraftSelection.value = oldComponent?.current_aircraft_no || ''
  replacementResult.value = null
  await refreshReplacementPreview()
}

function lifecycleInstallationEvidence(lifecycle) {
  const events = lifecycle?.events || []
  return {
    installation_count: lifecycle?.usage_summary?.installation_count ?? null,
    installation_events: events
      .filter((event) => ['INSTALL', 'REMOVE'].includes(event.event_type))
      .map((event) => ({ event_time: event.event_time, event_type: event.event_type, detail: event.detail })),
  }
}

async function fetchReplacementEvidence(oldComponentNo, newComponentNo, locationHint = null) {
  try {
    const [oldResponse, newResponse, oldLifecycleResponse, newLifecycleResponse] = await Promise.all([
      getComponent(oldComponentNo),
      getComponent(newComponentNo),
      getComponentLifecycle(oldComponentNo),
      getComponentLifecycle(newComponentNo),
    ])
    const oldComponent = oldResponse.data
    const newComponent = newResponse.data
    const targetAircraftNo = oldComponent.current_aircraft_no || locationHint?.target_aircraft_no || null
    const targetPositionCode = oldComponent.current_position_code || locationHint?.target_position_code || null
    let assemblyRowsForEvidence = []
    if (targetAircraftNo) {
      const assemblyResponse = await getAircraftAssembly(targetAircraftNo)
      assemblyRowsForEvidence = assemblyResponse.data?.assembly || []
    }
    const targetOccupant = targetPositionCode
      ? assemblyRowsForEvidence.find((row) => row.position_code === targetPositionCode) || null
      : null
    return {
      old_component: {
        component_no: oldComponent.component_no,
        model_id: oldComponent.model_id ?? null,
        model_code: oldComponent.model_code || null,
        model_name: oldComponent.model_name || null,
        current_status: oldComponent.current_status,
        current_aircraft_no: oldComponent.current_aircraft_no || null,
        current_position_code: oldComponent.current_position_code || null,
        ...lifecycleInstallationEvidence(oldLifecycleResponse.data),
      },
      new_component: {
        component_no: newComponent.component_no,
        model_id: newComponent.model_id ?? null,
        model_code: newComponent.model_code || null,
        model_name: newComponent.model_name || null,
        current_status: newComponent.current_status,
        current_aircraft_no: newComponent.current_aircraft_no || null,
        current_position_code: newComponent.current_position_code || null,
        ...lifecycleInstallationEvidence(newLifecycleResponse.data),
      },
      target_aircraft_no: targetAircraftNo,
      target_position_code: targetPositionCode,
      target_position_occupant: targetOccupant?.component_no || null,
    }
  } catch (error) {
    return {
      old_component_no: oldComponentNo,
      new_component_no: newComponentNo,
      evidence_error: formatError(error),
    }
  }
}

function replacementEvidenceEqual(before, after) {
  return JSON.stringify(before) === JSON.stringify(after)
}

async function submitReplacement() {
  replacementSubmitting.value = true
  try {
    replacementResult.value = null
    const request = {
      ...replacementPayload,
      old_component_no: replacementPayload.old_component_no.trim(),
      new_component_no: replacementPayload.new_component_no.trim(),
    }
    const before = await fetchReplacementEvidence(request.old_component_no, request.new_component_no)
    let outcome
    try {
      const response = await replaceComponent(request)
      outcome = {
        success: true, status: 200, error_code: null,
        message: response.message || '更换事务执行成功', data: response.data, details: null,
      }
    } catch (error) {
      outcome = {
        success: false, status: error.status || 0,
        error_code: error.error_code || error.code || 'REQUEST_FAILED',
        message: error.message || '更换请求被拒绝', data: null,
        details: error.details || error.detail || null,
      }
    }
    const after = await fetchReplacementEvidence(
      request.old_component_no,
      request.new_component_no,
      before,
    )
    replacementResult.value = {
      ...outcome, request, before, after, occurred_at: new Date().toISOString(),
      sideEffectFree: outcome.success ? null : replacementEvidenceEqual(before, after),
    }
    await Promise.all([loadReferenceData(), loadRemoveCandidates(), loadReplacementAvailableCandidates()])
    await Promise.all([refreshRemovePreview(), refreshReplacementPreview()])
  } finally {
    replacementSubmitting.value = false
  }
}

function initializeRetirementSelection() {
  const selected = components.value.find(
    (component) => component.component_no === retirementPayload.component_no,
  )
  if (selected && ['available', 'maintenance_pending'].includes(selected.current_status)) {
    retirementCandidateSelection.value = selected.component_no
    return
  }
  const fallback = retirementCandidates.value.find(
    (component) => ['available', 'maintenance_pending'].includes(component.current_status),
  )
  if (fallback) {
    retirementPayload.component_no = fallback.component_no
    retirementCandidateSelection.value = fallback.component_no
  } else {
    retirementCandidateSelection.value = selected?.component_no || ''
  }
}

async function refreshRetirementPreview() {
  const requestId = ++retirementPreviewRequestId
  retirementPreviewError.value = null
  retirementComponentDetail.value = null
  retirementLifecycle.value = null
  retirementMaintenanceOrders.value = []
  const componentNo = retirementPayload.component_no.trim()
  if (!componentNo) return

  retirementPreviewLoading.value = true
  try {
    const [componentResponse, lifecycleResponse, maintenanceResponse] = await Promise.all([
      getComponent(componentNo),
      getComponentLifecycle(componentNo),
      listMaintenanceOrders({ page: 1, page_size: 100, component_no: componentNo }),
    ])
    if (requestId !== retirementPreviewRequestId) return
    retirementComponentDetail.value = componentResponse.data
    retirementLifecycle.value = lifecycleResponse.data
    retirementMaintenanceOrders.value = maintenanceResponse.data || []
  } catch (error) {
    if (requestId === retirementPreviewRequestId) retirementPreviewError.value = error
  } finally {
    if (requestId === retirementPreviewRequestId) retirementPreviewLoading.value = false
  }
}

function applyRetirementCandidate() {
  if (!retirementCandidateSelection.value) return
  retirementPayload.component_no = retirementCandidateSelection.value
  retirementResult.value = null
  refreshRetirementPreview()
}

function handleRetirementComponentInput() {
  const matched = components.value.find(
    (component) => component.component_no === retirementPayload.component_no.trim(),
  )
  retirementCandidateSelection.value = matched?.component_no || ''
  retirementResult.value = null
}

function retirementScenarioAvailable(scenario) {
  if (!scenario.requiredStatus) return true
  return components.value.some((component) => component.current_status === scenario.requiredStatus)
}

async function fillRetirementScenario(scenario) {
  const nextPayload = { ...scenario.payload }
  if (scenario.preferredStatus) {
    const preferred = components.value.find(
      (component) => component.component_no === nextPayload.component_no
        && scenario.preferredStatus.includes(component.current_status),
    ) || retirementCandidates.value.find(
      (component) => scenario.preferredStatus.includes(component.current_status),
    )
    if (preferred) nextPayload.component_no = preferred.component_no
  }
  if (scenario.requiredStatus) {
    const required = components.value.find(
      (component) => component.current_status === scenario.requiredStatus,
    )
    if (required) nextPayload.component_no = required.component_no
  }
  Object.assign(retirementPayload, nextPayload)
  retirementCandidateSelection.value = components.value.some(
    (component) => component.component_no === nextPayload.component_no,
  ) ? nextPayload.component_no : ''
  retirementResult.value = null
  await refreshRetirementPreview()
}

function retirementCandidateLabel(component) {
  const installedDetail = removeCandidates.value.find(
    (candidate) => candidate.component_no === component.component_no,
  )
  const location = installedDetail?.current_aircraft_no
    ? `${installedDetail.current_aircraft_no} / ${installedDetail.current_position_code || '-'}`
    : null
  const guidance = {
    available: '可普通退役',
    maintenance_pending: '可退役，需检查活动工单',
    installed: location ? `需先拆卸｜${location}` : '需先拆卸',
    under_maintenance: '应走维修完成流程',
    retired: '不可重复退役',
  }[component.current_status] || '交由数据库裁决'
  return `${component.component_no}｜${component.model_code || '-'}｜${component.model_name || '-'}｜${component.current_status}｜${guidance}`
}

async function fetchRetirementEvidence(componentNo, locationHint = null) {
  try {
    const [componentResponse, lifecycleResponse, maintenanceResponse] = await Promise.all([
      getComponent(componentNo),
      getComponentLifecycle(componentNo),
      listMaintenanceOrders({ page: 1, page_size: 100, component_no: componentNo }),
    ])
    const component = componentResponse.data
    const lifecycle = lifecycleResponse.data
    const activeOrders = (maintenanceResponse.data || [])
      .filter((order) => ['open', 'in_progress'].includes(order.status))
      .map((order) => ({
        maintenance_id: order.maintenance_id,
        status: order.status,
        cancel_reason: order.cancel_reason || null,
      }))
    const retiredEvents = (lifecycle?.events || [])
      .filter((event) => event.event_type === 'RETIRED')
      .map((event) => ({ event_time: event.event_time, detail: event.detail }))
    const observedAircraftNo = component.current_aircraft_no || locationHint?.observed_aircraft_no || null
    const observedPositionCode = component.current_position_code || locationHint?.observed_position_code || null
    let positionOccupant = null
    let activeInstallation = null
    if (observedAircraftNo) {
      const assemblyResponse = await getAircraftAssembly(observedAircraftNo)
      const assemblyRowsForEvidence = assemblyResponse.data?.assembly || []
      activeInstallation = assemblyRowsForEvidence.find((row) => row.component_no === componentNo) || null
      positionOccupant = observedPositionCode
        ? assemblyRowsForEvidence.find((row) => row.position_code === observedPositionCode)?.component_no || null
        : null
    }
    return {
      component: {
        component_no: component.component_no,
        model_code: component.model_code || null,
        model_name: component.model_name || null,
        current_status: component.current_status,
        current_aircraft_no: component.current_aircraft_no || null,
        current_position_code: component.current_position_code || null,
      },
      retirement_record: lifecycle?.retirement || null,
      retired_event_count: retiredEvents.length,
      retired_events: retiredEvents,
      active_maintenance_orders: activeOrders,
      active_installation: activeInstallation ? {
        position_code: activeInstallation.position_code,
        installed_at: activeInstallation.installed_at,
      } : null,
      observed_aircraft_no: observedAircraftNo,
      observed_position_code: observedPositionCode,
      observed_position_occupant: positionOccupant,
    }
  } catch (error) {
    return { component_no: componentNo, evidence_error: formatError(error) }
  }
}

function retirementEvidenceEqual(before, after) {
  return JSON.stringify(before) === JSON.stringify(after)
}

async function submitRetirement() {
  retirementSubmitting.value = true
  try {
    retirementResult.value = null
    const request = {
      component_no: retirementPayload.component_no.trim(),
      retired_at: retirementPayload.retired_at,
      reason: retirementPayload.reason.trim(),
      operator_no: retirementPayload.operator_no,
      open_cancel_reason: retirementHasOpenOrder.value ? retirementPayload.open_cancel_reason.trim() || null : null,
      remark: retirementPayload.remark.trim() || null,
    }
    const before = await fetchRetirementEvidence(request.component_no)
    let outcome
    try {
      const response = await retireComponent(request)
      outcome = {
        success: true, status: 200, error_code: null,
        message: response.message || '普通退役事务执行成功', data: response.data, details: null,
      }
    } catch (error) {
      outcome = {
        success: false, status: error.status || 0,
        error_code: error.error_code || error.code || 'REQUEST_FAILED',
        message: error.message || '普通退役请求被拒绝', data: null,
        details: error.details || error.detail || null,
      }
    }
    const after = await fetchRetirementEvidence(request.component_no, before)
    retirementResult.value = {
      ...outcome, request, before, after, occurred_at: new Date().toISOString(),
      sideEffectFree: outcome.success ? null : retirementEvidenceEqual(before, after),
    }
    await Promise.all([loadReferenceData(), loadRemoveCandidates(), loadReplacementAvailableCandidates()])
    await Promise.all([refreshRemovePreview(), refreshReplacementPreview(), refreshRetirementPreview()])
  } finally {
    retirementSubmitting.value = false
  }
}

function replacementNewCandidateLabel(component) {
  const match = compareComponentModels(replacementOldDetail.value, component)?.matches ? '同型号优先' : '其他可用部件'
  return `${component.component_no}｜${component.model_code || '-'}｜${component.model_name || '-'}｜${component.current_status}｜${match}`
}

function replacementOldCandidateLabel(component) {
  const location = component.current_aircraft_no
    ? `${component.current_aircraft_no} / ${component.current_position_code || '-'}`
    : '未读取到当前安装位置'
  return `${component.component_no}｜${location}｜${component.model_code || '-'}｜${component.model_name || '-'}｜${component.current_status}`
}

function compareComponentModels(oldComponent, newComponent) {
  if (!oldComponent || !newComponent) return null
  const fields = ['model_id', 'model_code', 'model_name']
  for (const field of fields) {
    const oldValue = oldComponent[field]
    const newValue = newComponent[field]
    if (oldValue !== null && oldValue !== undefined && oldValue !== ''
      && newValue !== null && newValue !== undefined && newValue !== '') {
      return {
        comparedBy: field,
        matches: String(oldValue).trim() === String(newValue).trim(),
      }
    }
  }
  return null
}

function replacementModelMatchLabel(oldComponent, newComponent) {
  const comparison = compareComponentModels(oldComponent, newComponent)
  if (!comparison) return '型号信息不足，数据库最终校验'
  return comparison.matches ? '同型号，可提交' : '型号不一致，数据库将拒绝'
}

function replacementModelLabel(component) {
  if (!component) return '-'
  return `${component.model_code || '-'}｜${component.model_name || '-'}`
}

function toJson(value) {
  return JSON.stringify(value, null, 2)
}
</script>
