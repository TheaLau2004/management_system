<template>
  <div>
    <div class="page-header">
      <h2>维修管理与风险</h2>
      <p>创建真实维修工单，并查看数据库中的维修积压、风险分类与工单历史。</p>
      <div class="snapshot-note">演示业务快照时间：{{ DEFAULT_AS_OF_TIME_LABEL }}</div>
    </div>

    <div class="card secondary-operation-section">
      <div class="card-header">
        创建维修工单
        <span class="muted">POST /api/v1/operations/maintenance/create</span>
      </div>
      <div class="operation-warning compact-operation-warning">
        此操作会真实写入当前演示数据库。快速场景仅填充表单，不会自动提交；如需恢复基线，请按 demo README 重建演示库。
      </div>

      <div class="operation-inline-presets" aria-label="维修工单快速填充场景">
        <span class="muted">快速填充：</span>
        <button
          v-for="scenario in createScenarios"
          :key="scenario.key"
          class="btn btn-outline btn-sm"
          type="button"
          :disabled="createSubmitting"
          @click="fillCreateScenario(scenario)"
        >
          {{ scenario.buttonText }}
        </button>
      </div>

      <div class="inbound-layout">
        <form class="form-grid inbound-form" @submit.prevent="submitCreateMaintenance">
          <label class="field field-span-2">
            <span>待维修部件候选</span>
            <select v-model="createCandidateSelection" :disabled="createCandidatesLoading" @change="applyCreateCandidate">
              <option value="">手工输入其他部件编号</option>
              <option v-for="component in createCandidates" :key="component.component_no" :value="component.component_no">
                {{ createCandidateLabel(component) }}
              </option>
            </select>
          </label>
          <label class="field">
            <span>部件编号</span>
            <input v-model.trim="createPayload.component_no" required @input="handleCreateComponentInput" @blur="refreshCreatePreview" />
          </label>
          <label class="field">
            <span>维修类型</span>
            <select v-model="createPayload.maintenance_type" required>
              <option value="scheduled">计划维修 scheduled</option>
              <option value="corrective">纠正维修 corrective</option>
              <option value="inspection">检查 inspection</option>
              <option value="overhaul">大修 overhaul</option>
              <option value="rework">返修 rework</option>
            </select>
          </label>
          <label class="field">
            <span>创建时间</span>
            <input v-model="createPayload.created_at" type="datetime-local" required />
          </label>
          <label class="field">
            <span>送修时间</span>
            <input v-model="createPayload.sent_at" type="datetime-local" required />
          </label>
          <label class="field">
            <span>责任人</span>
            <select v-model="createPayload.responsible_operator_no" required>
              <option v-for="operator in operators" :key="operator.operator_no" :value="operator.operator_no">
                {{ operator.operator_no }}｜{{ operator.name }}｜{{ operator.role }}
              </option>
            </select>
          </label>
          <label class="field field-span-2">
            <span>故障描述或维修依据</span>
            <textarea v-model.trim="createPayload.fault_description" rows="3" required></textarea>
          </label>
          <div class="form-actions field-span-2">
            <button class="btn btn-primary" type="submit" :disabled="createSubmitting || createPreviewLoading">
              {{ createSubmitting ? '正在创建...' : '提交创建维修工单' }}
            </button>
            <span class="muted">提交后由数据库校验部件状态、活动工单唯一性和时间规则。</span>
          </div>
        </form>

        <aside class="inbound-preview">
          <h3>创建前状态预览</h3>
          <div v-if="createPreviewLoading" class="state-card">正在读取部件与活动工单...</div>
          <div v-else-if="createPreviewError" class="inline-error">预览读取失败：{{ formatError(createPreviewError) }}</div>
          <template v-else-if="createComponentDetail">
            <dl class="preview-list">
              <div><dt>部件</dt><dd>{{ createComponentDetail.component_no }}</dd></div>
              <div><dt>型号</dt><dd>{{ createComponentDetail.model_name || createComponentDetail.model_no || '-' }}</dd></div>
              <div><dt>当前状态</dt><dd>{{ createComponentDetail.current_status }}</dd></div>
              <div><dt>活动维修工单</dt><dd>{{ activeMaintenanceOrder ? `#${activeMaintenanceOrder.maintenance_id} / ${activeMaintenanceOrder.status}` : '无' }}</dd></div>
              <div><dt>责任人</dt><dd>{{ selectedCreateOperator?.name || createPayload.responsible_operator_no }}</dd></div>
              <div><dt>维修类型</dt><dd>{{ maintenanceTypeText(createPayload.maintenance_type) }}</dd></div>
              <div><dt>故障描述</dt><dd>{{ createPayload.fault_description || '-' }}</dd></div>
            </dl>
            <div :class="['operation-risk', `operation-risk-${createRisk.level}`]">
              <strong>{{ createRisk.title }}</strong>
              <p>{{ createRisk.message }}</p>
            </div>
          </template>
          <div v-else class="empty-state">选择或输入部件编号后显示数据库当前状态。</div>
        </aside>
      </div>

      <div v-if="createResult" :class="['operation-result', createResultClass]">
        <div class="operation-result-title">
          <strong>{{ createResult.success ? '维修工单创建成功' : '数据库已拒绝创建维修工单' }}</strong>
          <span>{{ createResult.success ? '数据库事务：已提交' : '数据库事务：未产生业务副作用' }}</span>
        </div>
        <div class="operation-result-grid"><span>HTTP {{ createResult.status || '网络失败' }}</span><code>{{ createResult.error_code || 'SUCCESS' }}</code><span>{{ formatDateTime(createResult.occurred_at) }}</span></div>
        <p>{{ createResult.message }}</p>
        <div class="operation-result-summary">
          <div><span>部件编号</span><strong>{{ createResult.request.component_no }}</strong></div>
          <div><span>维修类型</span><strong>{{ createResult.request.maintenance_type }}</strong></div>
          <div><span>责任人</span><strong>{{ createResult.request.responsible_operator_no }}</strong></div>
          <div><span>维修工单 ID</span><strong>{{ createResult.data?.maintenance_id || '-' }}</strong></div>
          <div><span>失败无副作用</span><strong>{{ createResult.sideEffectFree === null ? '-' : (createResult.sideEffectFree ? '是' : '否，请复核') }}</strong></div>
        </div>
        <details>
          <summary>查看请求与前后证据</summary>
          <pre>{{ toJson({ request: createResult.request, before: createResult.before, after: createResult.after, details: createResult.details }) }}</pre>
        </details>
        <p v-if="createResult.success" class="alert alert-warning operation-reset-alert">本次写入已改变 demo 数据。需要重复演示时，请按 database/demo/README.md 重建演示库。</p>
      </div>
    </div>

    <section class="card secondary-operation-section">
      <div class="card-header">
        开始维修
        <span class="muted">POST /api/v1/operations/maintenance/start</span>
      </div>
      <div class="operation-warning compact-operation-warning">
        <strong>真实开始维修事务</strong>
        本区域写入 demo 数据库。工单候选来自真实维修列表；后端按 <code>component_no</code> 定位该部件的 open 工单。
      </div>
      <div class="operation-inline-presets">
        <span>快速填充，只填表：</span>
        <button class="btn btn-outline btn-sm" type="button" :disabled="startSubmitting || !openOrders.length" @click="fillStartScenario('legal')">填充合法开始维修样例</button>
        <button class="btn btn-outline btn-sm" type="button" :disabled="startSubmitting || !nonOpenOrders.length" @click="fillStartScenario('illegal')">填充非法开始维修样例：已开始或已完成工单</button>
        <span v-if="!openOrders.length" class="muted">当前没有 open 工单，请先创建维修工单。</span>
      </div>

      <div class="inbound-layout">
        <form class="form-grid inbound-form" @submit.prevent="submitStartMaintenance">
          <label class="field field-span-2" for="start-order-candidate">
            <span>open 工单候选</span>
            <select id="start-order-candidate" v-model="startOrderSelection" @change="applyStartOrderSelection">
              <option value="">手工输入部件编号</option>
              <option v-for="order in openOrders" :key="order.maintenance_id" :value="String(order.maintenance_id)">{{ maintenanceOrderLabel(order) }}</option>
            </select>
          </label>
          <label class="field">
            <span>部件编号 component_no</span>
            <input v-model.trim="startPayload.component_no" required @input="handleStartComponentInput" @blur="refreshStartPreview" />
          </label>
          <label class="field">
            <span>开始时间 started_at</span>
            <input v-model="startPayload.started_at" type="datetime-local" required />
          </label>
          <label class="field field-span-2">
            <span>操作员 operator_no</span>
            <select v-model="startPayload.operator_no" required>
              <option v-for="operator in operators" :key="operator.operator_no" :value="operator.operator_no">{{ operator.operator_no }}｜{{ operator.name }}｜{{ operator.role }}</option>
            </select>
          </label>
          <div class="form-actions field-span-2">
            <button class="btn btn-primary" type="submit" :disabled="startSubmitting || startPreviewLoading">{{ startSubmitting ? '正在开始维修...' : '提交开始维修' }}</button>
            <span class="muted">风险提示不会阻止提交，最终由数据库事务裁决。</span>
          </div>
        </form>

        <aside class="inbound-preview">
          <h3>开始维修前状态预览</h3>
          <div v-if="startPreviewLoading" class="state-card">正在读取工单和部件状态...</div>
          <div v-else-if="startPreviewError" class="inline-error">预览读取失败：{{ formatError(startPreviewError) }}</div>
          <template v-else>
            <dl class="preview-list">
              <div><dt>maintenance_id</dt><dd>{{ startSelectedOrder?.maintenance_id || '-' }}</dd></div>
              <div><dt>部件编号</dt><dd>{{ startPayload.component_no || '-' }}</dd></div>
              <div><dt>工单状态</dt><dd>{{ startSelectedOrder?.status || '-' }}</dd></div>
              <div><dt>部件状态</dt><dd>{{ startComponentDetail?.current_status || '-' }}</dd></div>
              <div><dt>维修类型</dt><dd>{{ maintenanceTypeText(startSelectedOrder?.maintenance_type) }}</dd></div>
              <div><dt>工单责任人</dt><dd>{{ startSelectedOrder?.responsible_operator_no || '-' }}</dd></div>
              <div><dt>本次操作员</dt><dd>{{ startPayload.operator_no }}</dd></div>
              <div><dt>开始时间</dt><dd>{{ formatDateTime(startPayload.started_at) }}</dd></div>
            </dl>
            <div :class="['operation-risk', `operation-risk-${startRisk.level}`]"><strong>{{ startRisk.title }}</strong><p>{{ startRisk.message }}</p></div>
          </template>
        </aside>
      </div>

      <div v-if="startResult" :class="['operation-result', workflowResultClass(startResult)]">
        <div class="operation-result-title"><strong>{{ startResult.success ? '开始维修成功' : '数据库已拒绝开始维修' }}</strong><span>{{ startResult.success ? '数据库事务：已提交' : '数据库事务：未产生业务副作用' }}</span></div>
        <div class="operation-result-grid"><span>HTTP {{ startResult.status || '网络失败' }}</span><code>{{ startResult.error_code || 'SUCCESS' }}</code><span>{{ formatDateTime(startResult.occurred_at) }}</span></div>
        <p>{{ startResult.message }}</p>
        <div class="operation-result-summary">
          <div><span>maintenance_id</span><strong>{{ startResult.data?.maintenance_id || startResult.before?.active_order?.maintenance_id || '-' }}</strong></div>
          <div><span>部件编号</span><strong>{{ startResult.request.component_no }}</strong></div>
          <div><span>开始时间</span><strong>{{ formatDateTime(startResult.request.started_at) }}</strong></div>
          <div><span>失败无副作用</span><strong>{{ startResult.sideEffectFree === null ? '-' : (startResult.sideEffectFree ? '是' : '否，请复核') }}</strong></div>
        </div>
        <details><summary>查看提交前后状态证据</summary><div class="evidence-grid"><div><strong>提交前</strong><pre>{{ toJson(startResult.before) }}</pre></div><div><strong>提交后</strong><pre>{{ toJson(startResult.after) }}</pre></div></div></details>
        <details v-if="startResult.details"><summary>查看后端错误详情</summary><pre>{{ toJson(startResult.details) }}</pre></details>
        <p v-if="startResult.success" class="alert alert-warning operation-reset-alert">demo 库状态已改变。如需恢复初始演示状态，请执行完整 reset、schema、seed、verify。</p>
      </div>
    </section>

    <section class="card secondary-operation-section">
      <div class="card-header">
        完成维修与不可修复退役
        <span class="muted">POST /api/v1/operations/maintenance/complete</span>
      </div>
      <div class="operation-warning compact-operation-warning">
        <strong>真实完成维修事务</strong>
        <code>repaired</code>、<code>needs_rework</code> 和 <code>irreparable</code> 均调用真实完成接口；不可修复时由同一数据库事务完成维修工单和部件退役。
      </div>
      <div class="operation-inline-presets">
        <span>快速填充，只填表：</span>
        <button class="btn btn-outline btn-sm" type="button" :disabled="completeSubmitting || !inProgressOrders.length" @click="fillCompleteScenario('repaired')">填充完成维修样例：已修复</button>
        <button class="btn btn-outline btn-sm" type="button" :disabled="completeSubmitting || !inProgressOrders.length" @click="fillCompleteScenario('needs_rework')">填充完成维修样例：需要返修</button>
        <button class="btn btn-outline btn-sm" type="button" :disabled="completeSubmitting || !inProgressOrders.length" @click="fillCompleteScenario('irreparable')">填充不可修复退役事务样例</button>
        <button class="btn btn-outline btn-sm" type="button" :disabled="completeSubmitting || !illegalCompleteOrders.length" @click="fillCompleteScenario('illegal')">填充非法完成维修样例：未开始或已完成工单</button>
        <span v-if="!inProgressOrders.length" class="muted">当前没有维修中的工单，请先开始维修。</span>
      </div>

      <div class="inbound-layout">
        <form class="form-grid inbound-form" @submit.prevent="submitCompleteMaintenance">
          <label class="field field-span-2" for="complete-order-candidate">
            <span>in_progress 工单候选</span>
            <select id="complete-order-candidate" v-model="completeOrderSelection" @change="applyCompleteOrderSelection">
              <option value="">手工输入部件编号</option>
              <option v-for="order in inProgressOrders" :key="order.maintenance_id" :value="String(order.maintenance_id)">{{ maintenanceOrderLabel(order) }}</option>
            </select>
          </label>
          <label class="field">
            <span>部件编号 component_no</span>
            <input v-model.trim="completePayload.component_no" required @input="handleCompleteComponentInput" @blur="refreshCompletePreview" />
          </label>
          <label class="field">
            <span>完成时间 completed_at</span>
            <input v-model="completePayload.completed_at" type="datetime-local" required />
          </label>
          <label class="field">
            <span>维修结果 result</span>
            <select v-model="completePayload.result" required @change="handleCompleteResultChange">
              <option value="repaired">repaired（已修复）</option>
              <option value="needs_rework">needs_rework（需要返修）</option>
              <option value="irreparable">irreparable（不可修复并退役）</option>
            </select>
          </label>
          <label class="field">
            <span>操作员 operator_no</span>
            <select v-model="completePayload.operator_no" required>
              <option v-for="operator in operators" :key="operator.operator_no" :value="operator.operator_no">{{ operator.operator_no }}｜{{ operator.name }}｜{{ operator.role }}</option>
            </select>
          </label>
          <template v-if="completePayload.result === 'irreparable'">
            <label class="field field-span-2"><span>退役原因 retirement_reason</span><textarea v-model.trim="completePayload.retirement_reason" rows="2" required></textarea></label>
            <label class="field"><span>退役时间 retired_at</span><input v-model="completePayload.retired_at" type="datetime-local" required /></label>
          </template>
          <label class="field field-span-2"><span>备注 remark</span><textarea v-model.trim="completePayload.remark" rows="2" placeholder="不可修复时写入退役记录；其他结果按后端现有语义处理"></textarea></label>
          <div class="form-actions field-span-2">
            <button class="btn btn-primary" type="submit" :disabled="completeSubmitting || completePreviewLoading">{{ completeSubmitting ? '正在完成维修...' : '提交完成维修' }}</button>
            <span class="muted">风险提示不会阻止非法场景提交，最终结果以数据库事务为准。</span>
          </div>
        </form>

        <aside class="inbound-preview">
          <h3>完成维修前状态预览</h3>
          <div v-if="completePreviewLoading" class="state-card">正在读取工单、部件和退役前提...</div>
          <div v-else-if="completePreviewError" class="inline-error">预览读取失败：{{ formatError(completePreviewError) }}</div>
          <template v-else>
            <dl class="preview-list">
              <div><dt>maintenance_id</dt><dd>{{ completeSelectedOrder?.maintenance_id || '-' }}</dd></div>
              <div><dt>部件编号</dt><dd>{{ completePayload.component_no || '-' }}</dd></div>
              <div><dt>工单状态</dt><dd>{{ completeSelectedOrder?.status || '-' }}</dd></div>
              <div><dt>部件状态</dt><dd>{{ completeComponentDetail?.current_status || '-' }}</dd></div>
              <div><dt>维修类型</dt><dd>{{ maintenanceTypeText(completeSelectedOrder?.maintenance_type) }}</dd></div>
              <div><dt>维修结果</dt><dd>{{ completePayload.result }}</dd></div>
              <div><dt>操作员</dt><dd>{{ completePayload.operator_no }}</dd></div>
              <div><dt>完成时间</dt><dd>{{ formatDateTime(completePayload.completed_at) }}</dd></div>
            </dl>
            <div :class="['operation-risk', `operation-risk-${completeRisk.level}`]"><strong>{{ completeRisk.title }}</strong><p>{{ completeRisk.message }}</p></div>
          </template>
        </aside>
      </div>

      <div v-if="completeResult" :class="['operation-result', workflowResultClass(completeResult)]">
        <div class="operation-result-title"><strong>{{ completeResult.success ? (completeResult.request.result === 'irreparable' ? '不可修复退役事务成功' : '完成维修成功') : '数据库已拒绝完成维修' }}</strong><span>{{ completeResult.success ? '数据库事务：已提交' : '数据库事务：未产生业务副作用' }}</span></div>
        <div class="operation-result-grid"><span>HTTP {{ completeResult.status || '网络失败' }}</span><code>{{ completeResult.error_code || 'SUCCESS' }}</code><span>{{ formatDateTime(completeResult.occurred_at) }}</span></div>
        <p>{{ completeResult.message }}</p>
        <div class="operation-result-summary">
          <div><span>maintenance_id</span><strong>{{ completeResult.data?.maintenance_id || completeResult.before?.active_order?.maintenance_id || '-' }}</strong></div>
          <div><span>部件编号</span><strong>{{ completeResult.request.component_no }}</strong></div>
          <div><span>维修结果</span><strong>{{ completeResult.request.result }}</strong></div>
          <div><span>retirement_id</span><strong>{{ completeResult.data?.retirement_id || '-' }}</strong></div>
          <div><span>失败无副作用</span><strong>{{ completeResult.sideEffectFree === null ? '-' : (completeResult.sideEffectFree ? '是' : '否，请复核') }}</strong></div>
        </div>
        <div v-if="completeResult.success && completeResult.request.result === 'irreparable'" class="alert alert-warning operation-reset-alert">维修工单已完成，结果为 irreparable；部件已进入 retired。退役证据见下方生命周期数据。</div>
        <details><summary>查看提交前后状态证据</summary><div class="evidence-grid"><div><strong>提交前</strong><pre>{{ toJson(completeResult.before) }}</pre></div><div><strong>提交后</strong><pre>{{ toJson(completeResult.after) }}</pre></div></div></details>
        <details v-if="completeResult.details"><summary>查看后端错误详情</summary><pre>{{ toJson(completeResult.details) }}</pre></details>
        <p v-if="completeResult.success" class="alert alert-warning operation-reset-alert">demo 库状态已改变。如需恢复初始演示状态，请执行完整 reset、schema、seed、verify。</p>
      </div>
    </section>

    <div class="card">
      <div class="card-header">
        维修风险与积压
        <span class="muted">共 {{ backlogRows.length }} 项</span>
      </div>
      <div v-if="backlogLoading" class="state-card">正在加载维修风险数据...</div>
      <div v-else-if="backlogError" class="inline-error">维修风险加载失败：{{ formatError(backlogError) }}</div>
      <div v-else-if="backlogRows.length === 0" class="empty-state">暂无维修风险项</div>
      <div v-else class="table-wrap">
        <table>
          <thead><tr><th>部件编号</th><th>积压类型</th><th>风险等级</th><th>等待起点</th><th>等待小时</th><th>口径说明</th></tr></thead>
          <tbody>
            <tr v-for="row in backlogRows" :key="`${row.component_no}-${row.backlog_type}`">
              <td><router-link :to="{ path: '/lifecycle', query: { component_no: row.component_no } }"><strong>{{ row.component_no }}</strong></router-link></td>
              <td>{{ backlogTypeText(row.backlog_type) }}</td>
              <td><span :class="riskClass(row.risk_category)">{{ riskText(row.risk_category) }}</span></td>
              <td>{{ formatDateTime(row.waiting_since) }}</td>
              <td>{{ row.waiting_hours ?? '-' }}</td>
              <td>{{ row.waiting_since_is_estimate ? '等待起点为系统估算值' : '使用业务记录时间' }}</td>
            </tr>
          </tbody>
        </table>
      </div>
    </div>

    <div class="card">
      <div class="card-header">
        维修工单列表
        <span class="muted">共 {{ orderMeta.total || 0 }} 条</span>
      </div>
      <div class="toolbar">
        <input v-model="filters.component_no" placeholder="部件编号" @keyup.enter="loadOrders(1)" />
        <select v-model="filters.status" @change="loadOrders(1)">
          <option value="">全部状态</option>
          <option value="open">已创建</option>
          <option value="in_progress">维修中</option>
          <option value="completed">已完成</option>
          <option value="cancelled">已取消</option>
        </select>
        <select v-model="filters.result" @change="loadOrders(1)">
          <option value="">全部结果</option>
          <option value="repaired">已修复</option>
          <option value="needs_rework">需要返修</option>
          <option value="irreparable">不可修复</option>
        </select>
        <button class="btn btn-primary" @click="loadOrders(1)">查询</button>
        <button class="btn btn-outline" @click="resetFilters">清空</button>
      </div>

      <div v-if="cancelTarget" class="maintenance-cancel-panel">
        <div class="operation-section-heading">
          <div>
            <h3>取消维修工单 #{{ cancelTarget.maintenance_id }}</h3>
            <p>{{ cancelTarget.component_no }}｜{{ maintenanceTypeText(cancelTarget.maintenance_type) }}</p>
          </div>
          <span class="badge badge-maintenance-pending">仅限 open 工单</span>
        </div>
        <div class="operation-warning compact-operation-warning">
          <strong>取消规则</strong>
          仅允许取消尚未开始的 open 工单。按照项目冻结规则，取消后工单变为 cancelled，部件仍保持 maintenance_pending；恢复可用必须另行执行“解除待维修”。
        </div>
        <form class="form-grid" @submit.prevent="submitCancelMaintenance">
          <div class="form-group form-span-2">
            <label for="maintenance-cancel-reason">取消原因</label>
            <textarea id="maintenance-cancel-reason" v-model.trim="cancelReason" rows="2" maxlength="255" required placeholder="请填写取消原因"></textarea>
          </div>
          <div class="form-group">
            <label for="maintenance-cancel-operator">操作员</label>
            <select id="maintenance-cancel-operator" v-model="cancelOperatorNo" required>
              <option v-for="operator in operators" :key="operator.operator_no" :value="operator.operator_no">
                {{ operator.operator_no }}｜{{ operator.name }}
              </option>
            </select>
          </div>
          <div class="form-actions">
            <button class="btn btn-danger" type="submit" :disabled="cancelSubmitting || !cancelReason.trim()">
              {{ cancelSubmitting ? '正在取消...' : '确认取消工单' }}
            </button>
            <button class="btn btn-outline" type="button" :disabled="cancelSubmitting" @click="closeCancelPanel">关闭</button>
          </div>
        </form>
        <div v-if="cancelError" class="inline-error">{{ formatError(cancelError) }}</div>
        <div v-if="cancelResult" :class="['operation-result', cancelResult.success ? 'operation-result-success' : 'operation-result-conflict']">
          <strong>{{ cancelResult.success ? '维修工单已取消' : '取消请求被拒绝' }}</strong>
          <p>{{ cancelResult.message }}</p>
          <div class="operation-result-summary">
            <div><span>工单状态</span><strong>{{ cancelResult.before?.target_order?.status || '-' }} → {{ cancelResult.after?.target_order?.status || '-' }}</strong></div>
            <div><span>部件状态</span><strong>{{ cancelResult.after?.component_status || '-' }}</strong></div>
            <div><span>取消原因</span><strong>{{ cancelResult.after?.target_order?.cancel_reason || cancelResult.request.cancel_reason }}</strong></div>
            <div><span>数据库事务</span><strong>{{ cancelResult.success ? '已提交' : '无业务副作用' }}</strong></div>
          </div>
        </div>
      </div>

      <div v-if="ordersLoading" class="state-card">正在加载真实维修工单...</div>
      <div v-else-if="ordersError" class="inline-error">维修工单加载失败：{{ formatError(ordersError) }}</div>
      <div v-else-if="orderRows.length === 0" class="empty-state">暂无维修工单</div>
      <div v-else class="table-wrap">
        <table>
          <thead><tr><th>ID</th><th>部件</th><th>类型</th><th>状态</th><th>结果</th><th>故障描述</th><th>创建</th><th>送修</th><th>开始</th><th>完成</th><th>责任人</th><th>取消原因</th><th>操作</th></tr></thead>
          <tbody>
            <tr v-for="row in orderRows" :key="row.maintenance_id">
              <td>{{ row.maintenance_id }}</td>
              <td><router-link :to="{ path: '/lifecycle', query: { component_no: row.component_no } }">{{ row.component_no }}</router-link></td>
              <td>{{ maintenanceTypeText(row.maintenance_type) }}</td>
              <td><span :class="orderStatusClass(row.status || row.database_current_status)">{{ orderStatusText(row.status || row.database_current_status) }}</span></td>
              <td>{{ resultText(row.result) }}</td>
              <td>{{ row.fault_description || '-' }}</td>
              <td>{{ formatDateTime(row.created_at) }}</td><td>{{ formatDateTime(row.sent_at) }}</td><td>{{ formatDateTime(row.started_at) }}</td><td>{{ formatDateTime(row.completed_at) }}</td>
              <td>{{ row.responsible_operator_no || '-' }}</td><td>{{ row.cancel_reason || '-' }}</td>
              <td>
                <button v-if="row.status === 'open'" class="btn btn-outline btn-sm" type="button" @click="openCancelPanel(row)">取消工单</button>
                <span v-else class="muted">-</span>
              </td>
            </tr>
          </tbody>
        </table>
      </div>

      <div class="pagination-bar">
        <button class="btn btn-outline btn-sm" :disabled="page <= 1 || ordersLoading" @click="loadOrders(page - 1)">上一页</button>
        <span>第 {{ page }} 页 / 共 {{ totalPages }} 页，每页 {{ pageSize }} 条</span>
        <button class="btn btn-outline btn-sm" :disabled="page >= totalPages || ordersLoading" @click="loadOrders(page + 1)">下一页</button>
      </div>
    </div>
  </div>
</template>

<script setup>
import { computed, onMounted, reactive, ref } from 'vue'
import { DEFAULT_AS_OF_TIME_LABEL } from '../api/config'
import { getComponent, getComponentLifecycle, listComponents } from '../api/modules/components'
import {
  cancelMaintenance,
  completeMaintenance,
  createMaintenanceOrder,
  getBacklog,
  listMaintenanceOrders,
  startMaintenance,
} from '../api/modules/maintenance'
import { formatDateTime, formatError } from '../utils/format'

const operators = [
  { operator_no: 'OP-DEMO-001', name: '张明远', role: '维修主管' },
  { operator_no: 'OP-DEMO-002', name: '李清航', role: '航线维修工程师' },
  { operator_no: 'OP-DEMO-003', name: '王若辰', role: '质量检查员' },
  { operator_no: 'OP-DEMO-004', name: '陈启航', role: '航材库房管理员' },
  { operator_no: 'OP-DEMO-005', name: '赵安宁', role: '适航审核员' },
  { operator_no: 'OP-DEMO-006', name: '周景行', role: '维修数据审计员' },
]

const createScenarios = [
  {
    key: 'pending-inspection',
    buttonText: '填充已有待维修部件建单样例',
    payload: {
      component_no: 'DEMO-C-FUEL-003', maintenance_type: 'inspection',
      fault_description: '演示维修建单：库存燃油调节阀入库复检发现回位迟滞，需要进行台架检测。',
      created_at: '2026-07-26T11:00', sent_at: '2026-07-26T11:15',
      responsible_operator_no: 'OP-DEMO-003',
    },
  },
  {
    key: 'active-order-conflict',
    buttonText: '填充冲突样例：已有活动工单',
    payload: {
      component_no: 'DEMO-C-AVN-002', maintenance_type: 'corrective',
      fault_description: '冲突演示：尝试为已有活动维修工单的航电部件再次创建工单。',
      created_at: '2026-07-26T11:30', sent_at: '2026-07-26T11:45',
      responsible_operator_no: 'OP-DEMO-003',
    },
  },
]

const backlogRows = ref([])
const orderRows = ref([])
const orderMeta = ref({ page: 1, page_size: 20, total: 0 })
const backlogLoading = ref(false)
const ordersLoading = ref(false)
const backlogError = ref(null)
const ordersError = ref(null)
const pageSize = 20
const filters = reactive({ component_no: '', status: '', result: '' })
const createPayload = reactive({ ...createScenarios[0].payload })
const createCandidates = ref([])
const createCandidateSelection = ref(createPayload.component_no)
const createComponentDetail = ref(null)
const createOrders = ref([])
const createCandidatesLoading = ref(false)
const createPreviewLoading = ref(false)
const createPreviewError = ref(null)
const createSubmitting = ref(false)
const createResult = ref(null)
let createPreviewRequestId = 0
const workflowOrders = ref([])
const workflowLoading = ref(false)
const startPayload = reactive({ component_no: '', started_at: '2026-07-30T10:00', operator_no: 'OP-DEMO-001' })
const startOrderSelection = ref('')
const startComponentDetail = ref(null)
const startPreviewLoading = ref(false)
const startPreviewError = ref(null)
const startSubmitting = ref(false)
const startResult = ref(null)
let startPreviewRequestId = 0
const completePayload = reactive({
  component_no: '', completed_at: '2026-07-31T16:00', operator_no: 'OP-DEMO-001',
  result: 'repaired', retirement_reason: '', retired_at: '2026-07-31T16:00', remark: '',
})
const completeOrderSelection = ref('')
const completeComponentDetail = ref(null)
const completePreviewLoading = ref(false)
const completePreviewError = ref(null)
const completeSubmitting = ref(false)
const completeResult = ref(null)
let completePreviewRequestId = 0
const cancelTarget = ref(null)
const cancelReason = ref('')
const cancelOperatorNo = ref('OP-DEMO-001')
const cancelSubmitting = ref(false)
const cancelError = ref(null)
const cancelResult = ref(null)

const page = computed(() => orderMeta.value.page || 1)
const totalPages = computed(() => Math.max(1, Math.ceil((orderMeta.value.total || 0) / pageSize)))
const activeMaintenanceOrder = computed(() => createOrders.value.find(
  (order) => ['open', 'in_progress'].includes(order.status || order.database_current_status),
) || null)
const selectedCreateOperator = computed(() => operators.find(
  (operator) => operator.operator_no === createPayload.responsible_operator_no,
) || null)
const createRisk = computed(() => {
  if (createPreviewLoading.value) return { level: 'neutral', title: '正在读取维修前提', message: '请稍候。' }
  if (!createComponentDetail.value) return { level: 'neutral', title: '尚未读取部件', message: '请选择或输入部件编号。' }
  const risks = []
  if (createComponentDetail.value.current_status !== 'maintenance_pending') {
    risks.push(`部件当前为 ${createComponentDetail.value.current_status}，不是 maintenance_pending`)
  }
  if (activeMaintenanceOrder.value) {
    risks.push(`已有活动工单 #${activeMaintenanceOrder.value.maintenance_id}（${activeMaintenanceOrder.value.status || activeMaintenanceOrder.value.database_current_status}）`)
  }
  if (createPayload.sent_at < createPayload.created_at) risks.push('送修时间早于创建时间')
  if (risks.length) return { level: 'danger', title: '预计创建会被拒绝', message: `${risks.join('；')}。` }
  return { level: 'success', title: '当前具备创建前提', message: '部件处于 maintenance_pending 且没有活动维修工单，可提交数据库事务。' }
})
const createResultClass = computed(() => {
  if (createResult.value?.success) return 'operation-result-success'
  if (createResult.value?.status === 409) return 'operation-result-conflict'
  return 'operation-result-error'
})
const openOrders = computed(() => workflowOrders.value.filter((order) => order.status === 'open'))
const inProgressOrders = computed(() => workflowOrders.value.filter((order) => order.status === 'in_progress'))
const nonOpenOrders = computed(() => workflowOrders.value.filter((order) => order.status !== 'open'))
const illegalCompleteOrders = computed(() => workflowOrders.value.filter((order) => order.status !== 'in_progress'))
const startSelectedOrder = computed(() => workflowOrders.value.find(
  (order) => String(order.maintenance_id) === startOrderSelection.value,
) || findOrderByComponentWithPriority(startPayload.component_no, [
  'open',
  'in_progress',
  'completed',
  'cancelled',
]))
const completeSelectedOrder = computed(() => workflowOrders.value.find(
  (order) => String(order.maintenance_id) === completeOrderSelection.value,
) || findOrderByComponentWithPriority(completePayload.component_no, [
  'in_progress',
  'open',
  'completed',
  'cancelled',
]))
const startRisk = computed(() => {
  if (startPreviewLoading.value) return { level: 'neutral', title: '正在读取开始维修前提', message: '请稍候。' }
  const risks = []
  if (!startSelectedOrder.value) risks.push('未找到该部件对应的维修工单')
  else if (startSelectedOrder.value.status !== 'open') risks.push(`工单当前为 ${startSelectedOrder.value.status}，不是 open`)
  if (startComponentDetail.value && startComponentDetail.value.current_status !== 'maintenance_pending') {
    risks.push(`部件当前为 ${startComponentDetail.value.current_status}，不是 maintenance_pending`)
  }
  if (risks.length) return { level: 'danger', title: '预计开始维修会被拒绝', message: `${risks.join('；')}。` }
  if (!startPayload.component_no) return { level: 'neutral', title: '尚未选择工单', message: '请选择 open 工单或手工输入部件编号。' }
  return { level: 'success', title: '当前具备开始维修前提', message: '工单为 open，部件处于 maintenance_pending，可提交数据库事务。' }
})
const completeRisk = computed(() => {
  if (completePreviewLoading.value) return { level: 'neutral', title: '正在读取完成维修前提', message: '请稍候。' }
  const risks = []
  if (!completeSelectedOrder.value) risks.push('未找到该部件对应的维修工单')
  else if (completeSelectedOrder.value.status !== 'in_progress') risks.push(`工单当前为 ${completeSelectedOrder.value.status}，不是 in_progress`)
  if (completeComponentDetail.value && completeComponentDetail.value.current_status !== 'under_maintenance') {
    risks.push(`部件当前为 ${completeComponentDetail.value.current_status}，不是 under_maintenance`)
  }
  if (completePayload.result === 'irreparable') {
    if (!completePayload.retirement_reason.trim()) risks.push('不可修复结果必须填写退役原因')
    if (completePayload.retired_at < completePayload.completed_at) risks.push('退役时间早于维修完成时间')
  }
  if (risks.length) return { level: 'danger', title: '预计完成维修会被拒绝', message: `${risks.join('；')}。` }
  if (!completePayload.component_no) return { level: 'neutral', title: '尚未选择工单', message: '请选择 in_progress 工单或手工输入部件编号。' }
  const outcome = { repaired: '部件预计恢复 available', needs_rework: '部件预计回到 maintenance_pending', irreparable: '部件预计在同一事务中进入 retired' }[completePayload.result]
  return { level: 'success', title: '当前具备完成维修前提', message: `${outcome}；最终结果以数据库事务为准。` }
})

onMounted(async () => {
  await Promise.all([loadBacklog(), loadOrders(1), loadCreateReferences(), loadWorkflowOrders()])
  await Promise.all([refreshCreatePreview(), initializeWorkflowForms()])
})

async function loadBacklog() {
  backlogLoading.value = true
  backlogError.value = null
  try {
    const result = await getBacklog()
    backlogRows.value = result.data || []
  } catch (error) {
    backlogError.value = error
    backlogRows.value = []
  } finally {
    backlogLoading.value = false
  }
}

async function loadOrders(nextPage = 1) {
  ordersLoading.value = true
  ordersError.value = null
  try {
    const result = await listMaintenanceOrders({
      page: nextPage,
      page_size: pageSize,
      component_no: filters.component_no.trim(),
      status: filters.status,
      result: filters.result,
    })
    orderRows.value = result.data || []
    orderMeta.value = result.meta || { page: nextPage, page_size: pageSize, total: orderRows.value.length }
  } catch (error) {
    ordersError.value = error
    orderRows.value = []
    orderMeta.value = { page: nextPage, page_size: pageSize, total: 0 }
  } finally {
    ordersLoading.value = false
  }
}

async function loadWorkflowOrders() {
  workflowLoading.value = true
  try {
    const response = await listMaintenanceOrders({ page: 1, page_size: 100 })
    workflowOrders.value = response.data || []
  } finally {
    workflowLoading.value = false
  }
}

async function initializeWorkflowForms() {
  const openOrder = openOrders.value[0]
  const inProgressOrder = inProgressOrders.value[0]
  if (openOrder) selectStartOrder(openOrder)
  if (inProgressOrder) selectCompleteOrder(inProgressOrder)
  await Promise.all([refreshStartPreview(), refreshCompletePreview()])
}

function selectStartOrder(order) {
  startOrderSelection.value = order ? String(order.maintenance_id) : ''
  startPayload.component_no = order?.component_no || ''
  startPayload.operator_no = order?.responsible_operator_no || startPayload.operator_no
  startResult.value = null
}

function selectCompleteOrder(order) {
  completeOrderSelection.value = order ? String(order.maintenance_id) : ''
  completePayload.component_no = order?.component_no || ''
  completePayload.operator_no = order?.responsible_operator_no || completePayload.operator_no
  completeResult.value = null
}

async function applyStartOrderSelection() {
  const order = workflowOrders.value.find((item) => String(item.maintenance_id) === startOrderSelection.value)
  selectStartOrder(order || null)
  await refreshStartPreview()
}

async function applyCompleteOrderSelection() {
  const order = workflowOrders.value.find((item) => String(item.maintenance_id) === completeOrderSelection.value)
  selectCompleteOrder(order || null)
  await refreshCompletePreview()
}

function handleStartComponentInput() {
  startOrderSelection.value = ''
  startResult.value = null
}

function handleCompleteComponentInput() {
  completeOrderSelection.value = ''
  completeResult.value = null
}

function findOrderByComponentWithPriority(componentNo, statuses) {
  const normalized = componentNo?.trim()
  if (!normalized) return null
  for (const status of statuses) {
    const matched = workflowOrders.value.find(
      (order) => order.component_no === normalized
        && (order.status || order.database_current_status) === status,
    )
    if (matched) return matched
  }
  return null
}

async function refreshStartPreview() {
  const requestId = ++startPreviewRequestId
  startPreviewError.value = null
  startComponentDetail.value = null
  if (!startPayload.component_no.trim()) return
  startPreviewLoading.value = true
  try {
    const response = await getComponent(startPayload.component_no.trim())
    if (requestId !== startPreviewRequestId) return
    startComponentDetail.value = response.data
  } catch (error) {
    if (requestId === startPreviewRequestId) startPreviewError.value = error
  } finally {
    if (requestId === startPreviewRequestId) startPreviewLoading.value = false
  }
}

async function refreshCompletePreview() {
  const requestId = ++completePreviewRequestId
  completePreviewError.value = null
  completeComponentDetail.value = null
  if (!completePayload.component_no.trim()) return
  completePreviewLoading.value = true
  try {
    const response = await getComponent(completePayload.component_no.trim())
    if (requestId !== completePreviewRequestId) return
    completeComponentDetail.value = response.data
  } catch (error) {
    if (requestId === completePreviewRequestId) completePreviewError.value = error
  } finally {
    if (requestId === completePreviewRequestId) completePreviewLoading.value = false
  }
}

async function fillStartScenario(kind) {
  const order = kind === 'legal' ? openOrders.value[0] : nonOpenOrders.value[0]
  if (!order) return
  selectStartOrder(order)
  startPayload.started_at = '2026-07-31T10:00'
  await refreshStartPreview()
}

async function fillCompleteScenario(kind) {
  const order = kind === 'illegal' ? illegalCompleteOrders.value[0] : inProgressOrders.value[0]
  if (!order) return
  selectCompleteOrder(order)
  completePayload.completed_at = '2026-07-31T16:00'
  completePayload.result = kind === 'illegal' ? 'repaired' : kind
  completePayload.retired_at = completePayload.completed_at
  completePayload.retirement_reason = completePayload.result === 'irreparable'
    ? '维修分解检查确认核心结构不可修复，按不可修复维修结果执行退役。'
    : ''
  completePayload.remark = completePayload.result === 'irreparable'
    ? '阶段 8.3.4 不可修复退役事务演示。'
    : ''
  await refreshCompletePreview()
}

function handleCompleteResultChange() {
  completeResult.value = null
  if (completePayload.result === 'irreparable') {
    completePayload.retired_at = completePayload.completed_at
    if (!completePayload.retirement_reason) {
      completePayload.retirement_reason = '维修分解检查确认部件不可修复，执行退役。'
    }
  }
}

async function fetchWorkflowEvidence(componentNo, maintenanceId = null, includeLifecycle = false) {
  try {
    const [componentResponse, ordersResponse, lifecycleResponse] = await Promise.all([
      getComponent(componentNo),
      listMaintenanceOrders({ page: 1, page_size: 100, component_no: componentNo }),
      includeLifecycle ? getComponentLifecycle(componentNo) : Promise.resolve({ data: null }),
    ])
    const orders = ordersResponse.data || []
    const targetOrder = maintenanceId
      ? orders.find((order) => Number(order.maintenance_id) === Number(maintenanceId))
      : orders.find((order) => ['open', 'in_progress'].includes(order.status)) || orders[0]
    const activeOrder = orders.find((order) => ['open', 'in_progress'].includes(order.status)) || null
    return {
      component_no: componentResponse.data.component_no,
      component_status: componentResponse.data.current_status,
      target_order: targetOrder ? {
        maintenance_id: targetOrder.maintenance_id,
        status: targetOrder.status,
        result: targetOrder.result || null,
        started_at: targetOrder.started_at || null,
        completed_at: targetOrder.completed_at || null,
        cancel_reason: targetOrder.cancel_reason || null,
      } : null,
      active_order: activeOrder ? {
        maintenance_id: activeOrder.maintenance_id,
        status: activeOrder.status,
        result: activeOrder.result || null,
      } : null,
      retirement: lifecycleResponse.data?.retirement || null,
      retirement_event: lifecycleResponse.data?.events?.find((event) => event.event_type === 'RETIRED') || null,
    }
  } catch (error) {
    return { component_no: componentNo, evidence_error: formatError(error) }
  }
}

function workflowEvidenceEqual(before, after) {
  return JSON.stringify(before) === JSON.stringify(after)
}

async function refreshWorkflowViews() {
  await Promise.all([loadWorkflowOrders(), loadOrders(page.value), loadBacklog(), loadCreateReferences()])
  await Promise.all([refreshStartPreview(), refreshCompletePreview(), refreshCreatePreview()])
}

function openCancelPanel(order) {
  if (order.status !== 'open') return
  cancelTarget.value = order
  cancelReason.value = ''
  cancelOperatorNo.value = operators.some((operator) => operator.operator_no === order.responsible_operator_no)
    ? order.responsible_operator_no
    : 'OP-DEMO-001'
  cancelError.value = null
  cancelResult.value = null
}

function closeCancelPanel() {
  cancelTarget.value = null
  cancelReason.value = ''
  cancelError.value = null
  cancelResult.value = null
}

async function submitCancelMaintenance() {
  const reason = cancelReason.value.trim()
  if (!cancelTarget.value || !reason) {
    cancelError.value = { message: '取消原因不能为空' }
    return
  }
  cancelSubmitting.value = true
  cancelError.value = null
  const request = {
    component_no: cancelTarget.value.component_no,
    cancel_reason: reason,
    operator_no: cancelOperatorNo.value,
  }
  const before = await fetchWorkflowEvidence(request.component_no, cancelTarget.value.maintenance_id)
  try {
    let outcome
    try {
      const response = await cancelMaintenance(request)
      outcome = {
        success: true,
        status: 200,
        error_code: null,
        message: response.message || '维修工单已取消，部件仍处于待维修状态。',
        data: response.data,
      }
    } catch (error) {
      outcome = {
        success: false,
        status: error.status || 0,
        error_code: error.error_code || error.code || 'REQUEST_FAILED',
        message: error.message || '取消维修工单请求被拒绝',
        details: error.details || error.detail || null,
      }
    }
    const after = await fetchWorkflowEvidence(request.component_no, cancelTarget.value.maintenance_id)
    cancelResult.value = {
      ...outcome,
      request,
      before,
      after,
      occurred_at: new Date().toISOString(),
      sideEffectFree: outcome.success ? null : workflowEvidenceEqual(before, after),
    }
    await refreshWorkflowViews()
  } finally {
    cancelSubmitting.value = false
  }
}

async function submitStartMaintenance() {
  startSubmitting.value = true
  startResult.value = null
  const request = { ...startPayload, component_no: startPayload.component_no.trim() }
  const maintenanceId = startSelectedOrder.value?.maintenance_id || null
  const before = await fetchWorkflowEvidence(request.component_no, maintenanceId)
  let outcome
  try {
    const response = await startMaintenance(request)
    outcome = { success: true, status: 200, error_code: null, message: response.message || '开始维修成功', data: response.data, details: null }
  } catch (error) {
    outcome = {
      success: false, status: error.status || 0, error_code: error.error_code || error.code || 'REQUEST_FAILED',
      message: error.message || '开始维修请求被拒绝', data: null, details: error.details || error.detail || null,
    }
  }
  const after = await fetchWorkflowEvidence(request.component_no, maintenanceId || outcome.data?.maintenance_id)
  startResult.value = {
    ...outcome, request, before, after, occurred_at: new Date().toISOString(),
    sideEffectFree: outcome.success ? null : workflowEvidenceEqual(before, after),
  }
  await refreshWorkflowViews()
  startSubmitting.value = false
}

async function submitCompleteMaintenance() {
  completeSubmitting.value = true
  completeResult.value = null
  const request = {
    component_no: completePayload.component_no.trim(),
    completed_at: completePayload.completed_at,
    operator_no: completePayload.operator_no,
    result: completePayload.result,
    retirement_reason: completePayload.result === 'irreparable' ? completePayload.retirement_reason.trim() : null,
    retired_at: completePayload.result === 'irreparable' ? completePayload.retired_at : null,
    remark: completePayload.remark.trim() || null,
  }
  const maintenanceId = completeSelectedOrder.value?.maintenance_id || null
  const includeLifecycle = request.result === 'irreparable'
  const before = await fetchWorkflowEvidence(request.component_no, maintenanceId, includeLifecycle)
  let outcome
  try {
    const response = await completeMaintenance(request)
    outcome = { success: true, status: 200, error_code: null, message: response.message || '完成维修成功', data: response.data, details: null }
  } catch (error) {
    outcome = {
      success: false, status: error.status || 0, error_code: error.error_code || error.code || 'REQUEST_FAILED',
      message: error.message || '完成维修请求被拒绝', data: null, details: error.details || error.detail || null,
    }
  }
  const after = await fetchWorkflowEvidence(request.component_no, maintenanceId || outcome.data?.maintenance_id, includeLifecycle)
  completeResult.value = {
    ...outcome, request, before, after, occurred_at: new Date().toISOString(),
    sideEffectFree: outcome.success ? null : workflowEvidenceEqual(before, after),
  }
  await refreshWorkflowViews()
  completeSubmitting.value = false
}

function maintenanceOrderLabel(order) {
  return `#${order.maintenance_id}｜${order.component_no}｜${order.status}｜${order.maintenance_type}｜责任人 ${order.responsible_operator_no}`
}

function workflowResultClass(value) {
  if (value.success) return 'operation-result-success'
  if (value.status === 409) return 'operation-result-conflict'
  return 'operation-result-error'
}

async function loadCreateReferences() {
  createCandidatesLoading.value = true
  try {
    const response = await listComponents({ page: 1, page_size: 100, current_status: 'maintenance_pending' })
    createCandidates.value = response.data || []
  } catch (error) {
    createPreviewError.value = error
  } finally {
    createCandidatesLoading.value = false
  }
}

async function refreshCreatePreview() {
  const requestId = ++createPreviewRequestId
  createPreviewError.value = null
  createComponentDetail.value = null
  createOrders.value = []
  if (!createPayload.component_no.trim()) return

  createPreviewLoading.value = true
  try {
    const [componentResponse, orderResponse] = await Promise.all([
      getComponent(createPayload.component_no.trim()),
      listMaintenanceOrders({ page: 1, page_size: 100, component_no: createPayload.component_no.trim() }),
    ])
    if (requestId !== createPreviewRequestId) return
    createComponentDetail.value = componentResponse.data
    createOrders.value = orderResponse.data || []
  } catch (error) {
    if (requestId === createPreviewRequestId) createPreviewError.value = error
  } finally {
    if (requestId === createPreviewRequestId) createPreviewLoading.value = false
  }
}

function applyCreateCandidate() {
  if (!createCandidateSelection.value) return
  createPayload.component_no = createCandidateSelection.value
  createResult.value = null
  refreshCreatePreview()
}

function handleCreateComponentInput() {
  const matched = createCandidates.value.find((item) => item.component_no === createPayload.component_no.trim())
  createCandidateSelection.value = matched?.component_no || ''
  createResult.value = null
}

async function fillCreateScenario(scenario) {
  Object.assign(createPayload, scenario.payload)
  createCandidateSelection.value = createCandidates.value.some(
    (item) => item.component_no === scenario.payload.component_no,
  ) ? scenario.payload.component_no : ''
  createResult.value = null
  await refreshCreatePreview()
}

async function fetchMaintenanceEvidence(componentNo) {
  try {
    const [componentResponse, orderResponse] = await Promise.all([
      getComponent(componentNo),
      listMaintenanceOrders({ page: 1, page_size: 100, component_no: componentNo }),
    ])
    const activeOrders = (orderResponse.data || [])
      .filter((order) => ['open', 'in_progress'].includes(order.status || order.database_current_status))
      .map((order) => ({
        maintenance_id: order.maintenance_id,
        status: order.status || order.database_current_status,
        maintenance_type: order.maintenance_type,
      }))
    return {
      component_no: componentResponse.data.component_no,
      current_status: componentResponse.data.current_status,
      active_maintenance_orders: activeOrders,
    }
  } catch (error) {
    return {
      component_no: componentNo,
      evidence_error: formatError(error),
    }
  }
}

function maintenanceEvidenceEqual(before, after) {
  return JSON.stringify(before) === JSON.stringify(after)
}

async function submitCreateMaintenance() {
  createSubmitting.value = true
  createResult.value = null
  const request = { ...createPayload, component_no: createPayload.component_no.trim() }
  const before = await fetchMaintenanceEvidence(request.component_no)
  let outcome
  try {
    const response = await createMaintenanceOrder(request)
    outcome = {
      success: true,
      status: 200,
      error_code: null,
      message: response.message || '维修工单创建成功',
      data: response.data,
      details: null,
    }
  } catch (error) {
    outcome = {
      success: false,
      status: error.status || 0,
      error_code: error.error_code || error.code || 'REQUEST_FAILED',
      message: error.message || '维修工单创建请求被拒绝',
      data: null,
      details: error.details || error.detail || null,
    }
  }

  const after = await fetchMaintenanceEvidence(request.component_no)
  createResult.value = {
    ...outcome,
    request,
    before,
    after,
    occurred_at: new Date().toISOString(),
    sideEffectFree: outcome.success ? null : maintenanceEvidenceEqual(before, after),
  }
  await Promise.all([loadCreateReferences(), loadBacklog(), loadOrders(1), refreshCreatePreview()])
  createSubmitting.value = false
}

function createCandidateLabel(component) {
  return `${component.component_no}｜${component.model_name || component.model_no || '-'}｜${component.current_status}`
}

function toJson(value) {
  return JSON.stringify(value, null, 2)
}

function resetFilters() {
  filters.component_no = ''
  filters.status = ''
  filters.result = ''
  loadOrders(1)
}

function backlogTypeText(value) {
  return { missing_order: '缺少活动维修工单', open: '待开始维修', in_progress: '维修中' }[value] || value || '-'
}

function riskText(value) {
  return { missing_order: '缺少活动维修工单', overdue: '已超期', warning: '预警', normal: '正常' }[value] || value || '-'
}

function riskClass(value) {
  return {
    missing_order: 'badge badge-under-maintenance',
    overdue: 'badge badge-danger',
    warning: 'badge badge-maintenance-pending',
    normal: 'badge badge-available',
  }[value] || 'badge badge-neutral'
}

function orderStatusText(value) {
  return { open: '已创建', in_progress: '维修中', completed: '已完成', cancelled: '已取消' }[value] || value || '-'
}

function orderStatusClass(value) {
  return {
    open: 'badge badge-maintenance-pending',
    in_progress: 'badge badge-under-maintenance',
    completed: 'badge badge-available',
    cancelled: 'badge badge-neutral',
  }[value] || 'badge badge-neutral'
}

function resultText(value) {
  return { repaired: '已修复', needs_rework: '需要返修', irreparable: '不可修复' }[value] || value || '-'
}

function maintenanceTypeText(value) {
  return { scheduled: '计划维修', corrective: '纠正维修', inspection: '检查', overhaul: '大修', rework: '返修' }[value] || value || '-'
}
</script>
