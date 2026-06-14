<template>
  <div>
    <div class="page-header">
      <h2>非法操作拦截演示</h2>
      <p>验证数据库层面的业务规则拦截能力 · 以下操作均被触发器拒绝</p>
    </div>

    <div class="demo-grid">
      <!-- 演示 1 -->
      <div class="demo-card">
        <h3>🚫 退役部件安装</h3>
        <p>尝试将已退役的部件 <code>CMP-RAD-RET-001</code> 安装到飞机上</p>
        <button class="btn btn-danger" @click="test('retired-install')">执行测试</button>
        <div v-if="results['retired-install']" :class="'demo-result ' + (results['retired-install'].success ? 'success' : 'error')">
          {{ results['retired-install'].error }}
        </div>
      </div>

      <!-- 演示 2 -->
      <div class="demo-card">
        <h3>⚠️ 重复安装</h3>
        <p>尝试将已装机的 <code>CMP-ENG-001</code> 再次安装到另一架飞机</p>
        <button class="btn btn-danger" @click="test('duplicate-install')">执行测试</button>
        <div v-if="results['duplicate-install']" :class="'demo-result ' + (results['duplicate-install'].success ? 'success' : 'error')">
          {{ results['duplicate-install'].error }}
        </div>
      </div>

      <!-- 演示 3 -->
      <div class="demo-card">
        <h3>🗑️ 物理删除核心数据</h3>
        <p>尝试直接 DELETE 部件 <code>CMP-ENG-001</code>（应被触发器拒绝）</p>
        <button class="btn btn-danger" @click="test('delete-component')">执行测试</button>
        <div v-if="results['delete-component']" :class="'demo-result ' + (results['delete-component'].success ? 'success' : 'error')">
          {{ results['delete-component'].error }}
        </div>
      </div>
    </div>
  </div>
</template>

<script setup>
import { reactive } from 'vue'
import { performIllegalAction } from '../api/mock.js'

const results = reactive({})

async function test(action) {
  results[action] = await performIllegalAction(action)
}
</script>
