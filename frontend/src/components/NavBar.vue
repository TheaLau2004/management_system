<template>
  <aside class="sidebar">
    <div class="sidebar-header">
      <h1>航空部件生命周期<br>与维修管理系统</h1>
      <div class="subtitle">Aviation Component Lifecycle</div>
    </div>
    <nav class="sidebar-nav">
      <router-link to="/dashboard" class="nav-item" active-class="router-link-active">
        <span class="nav-icon">📊</span> 仪表盘
      </router-link>
      <router-link to="/components" class="nav-item" active-class="router-link-active">
        <span class="nav-icon">📦</span> 部件台账
      </router-link>
      <router-link to="/lifecycle" class="nav-item" active-class="router-link-active">
        <span class="nav-icon">🔍</span> 生命周期追溯
      </router-link>
      <router-link to="/aircraft-assembly" class="nav-item" active-class="router-link-active">
        <span class="nav-icon">✈</span> 飞机装配
      </router-link>
      <router-link to="/maintenance" class="nav-item" active-class="router-link-active">
        <span class="nav-icon">🛠</span> 维修管理
      </router-link>
      <router-link to="/analytics" class="nav-item" active-class="router-link-active">
        <span class="nav-icon">▥</span> 综合统计
      </router-link>
      <router-link to="/operations" class="nav-item" active-class="router-link-active">
        <span class="nav-icon">🔧</span> 装机 / 拆卸 / 更换
      </router-link>
      <router-link to="/flights" class="nav-item" active-class="router-link-active">
        <span class="nav-icon">✈️</span> 飞行日志
      </router-link>
      <router-link to="/retirements" class="nav-item" active-class="router-link-active">
        <span class="nav-icon">🗑️</span> 部件退役
      </router-link>
      <router-link to="/illegal-demo" class="nav-item" active-class="router-link-active">
        <span class="nav-icon">🚫</span> 非法操作拦截演示
      </router-link>
    </nav>
  </aside>
</template>

<script setup>
</script>
