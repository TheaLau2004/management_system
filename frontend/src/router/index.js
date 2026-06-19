import { createRouter, createWebHistory } from 'vue-router'
import Dashboard from '../views/Dashboard.vue'
import Components from '../views/Components.vue'
import Operations from '../views/Operations.vue'
import Maintenance from '../views/Maintenance.vue'
import Flights from '../views/Flights.vue'
import Retirements from '../views/Retirements.vue'
import Lifecycle from '../views/Lifecycle.vue'
import IllegalDemo from '../views/IllegalDemo.vue'
import AircraftAssembly from '../views/AircraftAssembly.vue'
import Analytics from '../views/Analytics.vue'

const routes = [
  { path: '/', redirect: '/dashboard' },
  { path: '/dashboard', name: 'Dashboard', component: Dashboard, meta: { title: '仪表盘' } },
  { path: '/components', name: 'Components', component: Components, meta: { title: '部件台账' } },
  { path: '/lifecycle', name: 'Lifecycle', component: Lifecycle, meta: { title: '生命周期追溯' } },
  { path: '/aircraft-assembly', name: 'AircraftAssembly', component: AircraftAssembly, meta: { title: '飞机装配清单' } },
  { path: '/maintenance', name: 'Maintenance', component: Maintenance, meta: { title: '维修管理' } },
  { path: '/analytics', name: 'Analytics', component: Analytics, meta: { title: '综合统计分析' } },
  { path: '/operations', name: 'Operations', component: Operations, meta: { title: '装机 / 拆卸 / 更换' } },
  { path: '/flights', name: 'Flights', component: Flights, meta: { title: '飞行日志' } },
  { path: '/retirements', name: 'Retirements', component: Retirements, meta: { title: '部件退役' } },
  { path: '/illegal-demo', name: 'IllegalDemo', component: IllegalDemo, meta: { title: '非法操作拦截演示' } },
]

const router = createRouter({
  history: createWebHistory(),
  routes,
})

export default router
